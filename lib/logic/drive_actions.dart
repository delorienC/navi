import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/own_trail.dart';
import 'game/sign_game.dart';
import 'limit_actions.dart';
import 'speed_watch.dart';
import 'time_window.dart';
import 'navi_controller.dart';
import 'road_report.dart';
import 'trip_inputs.dart';

/// The inputs of the driver without a window: the same actions the buttons
/// make. Each one remembers how to take itself back for "zurück".
class DriveActions {
  final NaviController _c;
  final _undo = <Future<void> Function()>[];
  late final LimitActions _limit = LimitActions(_c);

  DriveActions(this._c);

  /// Moves what was entered last for "minus 20 Meter"; null: a limit.
  bool Function(int meters)? _move;

  /// Counts the inputs that can be taken back.
  int inputs = 0;

  SignGame get game => _c.game;

  /// "minus" after an input that cannot move must not move an older one.
  void nothingToMove() => _move = (_) => false;

  /// The last input was signs of the game.
  bool get movesSigns => _move != null;

  /// Where the car is, or where it was [meters] before the place of
  /// [spokenAt], with the direction of travel; null without a position.
  ({LatLng at, double? bearing})? here(int? meters, {DateTime? spokenAt}) {
    final back = meters == null ? null : wayBack(meters, spokenAt: spokenAt);
    final at = back ?? _c.me;
    // On a curve the way there ran in another direction than now.
    final bearing = back == null ? null : _c.limits.bearingBack(back);
    return at == null ? null : (at: at, bearing: bearing ?? _c.heading);
  }

  /// The place [meters] before the one at [spokenAt], null if unknown.
  LatLng? wayBack(int meters, {DateTime? spokenAt}) =>
      _c.limits.placeBack(meters.toDouble(), spokenAt: spokenAt);

  /// The direction driven at [at], a place behind the car.
  double? bearingAt(LatLng at) => _c.limits.bearingBack(at);

  /// The own limit in force and where it began, for "minus" after it.
  int? get limitKmh => _c.limits.own.setLimit?.kmh;
  LatLng? get limitStart => _c.limits.ownStart;

  /// The place [meters] before [from], which the car has passed.
  LatLng? placeBefore(LatLng from, int meters) => _c.limits.placeBefore(from, meters.toDouble());

  /// Does [back] too when the input made since [before] inputs is taken back.
  void alsoUndo(int before, void Function() back) {
    if (inputs == before || _undo.isEmpty) return;
    final last = _undo.removeLast();
    _undo.add(() async {
      await last();
      back();
    });
  }

  /// True if there is something "zurück" would take back.
  bool get canUndo => _undo.isNotEmpty;

  /// Sets the own limit. The value already in force stays.
  void setLimit(int sign, {TimeWindow? window}) {
    final own = _c.limits.own;
    final before = own.active ? own.sign : null, hours = own.window;
    final length = _c.limits.lengthState;
    _limit.setLimit(sign, toggle: false, window: window);
    remember(() async {
      if (own.active && own.sign == sign && before != sign) _c.limits.dropOpenStretch();
      _restoreLimit(before, hours);
      _c.limits.restoreLength(length);
    });
  }

  /// "Tempo 80 für 2 Kilometer": the limit just set holds [meters] from the
  /// place of the sign; one that was in force before counts from [meters]
  /// behind the car ([back], "minus"). "Tempo 80" again keeps its beginning.
  void limitLength(int meters, {required bool inForce, int back = 0}) => _c.limits
      .setLength(meters, since: inForce ? math.max(0, _c.limits.limitDriven - back) : 0);

  /// True if [sign] with [window] is the limit set.
  bool inForce(int sign, TimeWindow? window) {
    final own = _c.limits.own;
    return own.active && own.sign == sign && own.window == window;
  }

  void _restoreLimit(int? sign, [TimeWindow? window]) {
    _c.limits.restoreReplaced(); // what the new limit replaced comes back
    final own = _c.limits.own;
    if (own.sign == sign && own.window == window) return;
    sign == null ? _c.limits.release() : _c.limits.tapSign(sign, window: window);
  }

  /// Hours for the limit just set; the value, null if there is none. "zurück"
  /// takes back the limit and its hours together.
  int? addHours(TimeWindow window) => _c.limits.setHours(window);

  /// "Ortschaft": 50 applies; "zurück" brings the state before back.
  void startTown() {
    final before = _c.limits.townState;
    _c.limits.startTown();
    remember(() async => _c.limits.restoreTown(before));
  }

  /// "Ortschaft Ende": 50 does not apply; "zurück" brings the state before back.
  void endTown() {
    final before = _c.limits.townState;
    _c.limits.endTown();
    remember(() async => _c.limits.restoreTown(before));
  }

  /// "minus 20 Meter": [set] a sign as if the car stood [meters] before the
  /// place where it was at [spokenAt].
  void placedBack(int meters, void Function() set, {DateTime? spokenAt}) =>
      _c.limits.placedBack(meters.toDouble(), set, spokenAt: spokenAt);

  /// What was just set moves back; false if there is nothing.
  bool moveBack(int meters) => _move?.call(meters) ?? _c.limits.moveBack(meters.toDouble());

  /// Roadworks at the car, with a limit or without. In running roadworks a
  /// value changes their limit.
  void startRoadworks(int? kmh) {
    final own = _c.limits.own;
    final limitBefore = own.active ? own.sign : null;
    final open = _c.reports.openRoadworks;
    final kmhBefore = open?.kmh;
    final ok = kmh == null ? _limit.startRoadworks() : _limit.setRoadworks(kmh);
    if (!ok) return;
    final made = _c.reports.openRoadworks;
    remember(() async {
      if (open != null) {
        _c.reports.setRoadworksLimit(kmhBefore);
      } else if (made != null) {
        _c.reports.remove(made.id);
      }
      if (kmh != null) _restoreLimit(limitBefore);
    });
  }

  /// The roadworks end here: their limit ends, the stretch stays on the map.
  /// Not taken back by "zurück".
  void endRoadworks() {
    if (!_limit.endRoadworks()) return;
    _undo.clear();
    _move = null;
  }

  /// "Baustelle 2 Kilometer voraus": [meters] ahead of the place where the
  /// driver spoke ([spokenAt]). On a route the mark is set at once, else the
  /// roadworks are noted until the way has been driven. [AheadResult.none]
  /// when the position is not known.
  AheadResult roadworksAhead(int meters, {DateTime? spokenAt}) {
    final me = _c.me;
    if (me == null) return AheadResult.none;
    final works = _c.reporter.works;
    final route = _c.engine?.route;
    final made = works.announce(meters, _c.limits.drivenSince(spokenAt),
        route: route, along: _c.along, here: me);
    _c.tripInputs.add(TripKind.works, made?.position ?? me, _c.heading, ref: made?.id);
    if (made == null) {
      remember(() async => works.cancelNote());
      return AheadResult.noted;
    }
    remember(() async => _c.reports.remove(made.id));
    return AheadResult.marked;
  }

  /// "Baustelle weg": the nearest remembered roadworks at the car, with the
  /// limit they were saved with, disappear. False if there are none.
  bool roadworksGone() {
    final me = _c.me;
    if (me == null) return false;
    final r = _c.reports.nearestWorks(me, _c.speed > 1 ? _c.heading : null);
    if (r == null) return false;
    final own = _c.limits.own;
    final releaseSign = r.open && r.kmh != null && own.active && own.sign == r.kmh ? own.sign : null;
    _c.noteCenter.roadworksGone(r);
    _c.reports.remove(r.id);
    if (releaseSign != null) _c.limits.release(); // closes and saves its stretch: then that goes too
    final trails = r.kmh == null ? <OwnTrail>[] : _c.limits.forgetStretches(r.position, r.kmh!);
    remember(() async {
      _c.noteCenter.roadworksGoneUndone(r.id);
      _c.reports.restore(r);
      _c.limits.restoreStretches(trails);
      if (releaseSign != null) _c.limits.tapSign(releaseSign);
    });
    return true;
  }

  /// Reports a closure or a jam ahead; one that is already made stays.
  void block(ReportKind kind) {
    if (_c.reports.has(kind)) return;
    _c.reporter.reportBlock(kind).then((_) {
      final made = _c.reports.ofKind(kind);
      if (made != null) remember(() => _c.reporter.undo(made.id));
    });
  }

  /// Takes back the last input; false if there was none.
  Future<bool> undo() async {
    if (_undo.isEmpty) return false;
    _move = null;
    await _undo.removeLast()();
    return true;
  }

  /// Notes how to take an input back, and how to move it ([moveBack]).
  void remember(Future<void> Function() back, {bool Function(int meters)? moveBack}) {
    _move = moveBack;
    inputs++;
    _undo.add(back);
    if (_undo.length > 10) _undo.removeAt(0);
  }
}

/// What "Baustelle voraus" did: [marked] on the route, [noted] until driven,
/// [none] without a position.
enum AheadResult { marked, noted, none }
