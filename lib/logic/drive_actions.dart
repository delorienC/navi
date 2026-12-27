import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/own_trail.dart';
import 'ahead_plans.dart';
import 'game/sign_kind.dart';
import 'own_limit.dart';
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

  DriveActions(this._c) {
    onUnclear = (heard, at, bearing, when) => _c.tripInputs.unclear(heard, at, bearing, when);
  }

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

  /// Where a sign about right of way said at [at] belongs: at its junction.
  ({LatLng at, double? bearing})? junctionFor(SignKind kind, LatLng at) =>
      _c.way.junctionFor(kind, at, _c.limits.routeLimits?.ways ?? const []);

  /// "Ampel gibt es nicht": hides the one of the map; how to show it again.
  Future<void Function()?> hideProvided(SignKind kind) => _c.way.hideProvided(kind);

  /// The place [meters] before the one at [spokenAt], null if unknown.
  LatLng? wayBack(int meters, {DateTime? spokenAt}) => _c.limits.placeBack(meters.toDouble(), spokenAt: spokenAt);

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

  /// "Tempolimit löschen": the old limit remembered here; its value (-1 for a
  /// lifting), null if there is none.
  int? removeLimit(int? kmh) {
    final gone = _c.limits.removeHere(kmh);
    if (gone != null) remember(() async => gone.back());
    return gone?.kmh;
  }

  /// How long ago (m) the car passed [p] and in which direction.
  ({double metres, double? bearing})? passed(LatLng p) => _c.limits.passed(p);

  /// "Ortschaft löschen": the border remembered here. True if a town began
  /// there, false if one ended, null if there is none.
  bool? removeTown({required bool end}) {
    final gone = _c.limits.removeTownHere(end: end);
    if (gone != null) remember(() async => gone.back());
    return gone?.start;
  }

  /// "Tempo 60 rechts": the limit for the exit, made when the car takes it.
  void exitLimit(int kmh, {bool left = false}) {
    final heard = _c.tripInputs.heardNow;
    var taken = false;
    _c.limits.exitPlan.set(
      kmh,
      left: left,
      onTake: (slipRoad) {
        taken = true;
        void set() {
          _limit.setLimit(kmh, toggle: false);
          if (slipRoad) _c.limits.markExit();
        }

        heard == null ? set() : unawaited(_c.tripInputs.heardFrom(heard, set));
      },
    );
    remember(() async {
      if (!taken) return _c.limits.exitPlan.cancel();
      if (!inForce(kmh, null)) return;
      _c.limits.dropOpenStretch();
      _restoreLimit(null);
    });
  }

  /// "Tempo 80 für 2 Kilometer": the limit just set holds [meters] from the
  /// place of the sign; one that was in force before counts from [meters]
  /// behind the car ([back], "minus"). "Tempo 80" again keeps its beginning.
  void limitLength(int meters, {required bool inForce, int back = 0}) =>
      _c.limits.setLength(meters, since: inForce ? math.max(0, _c.limits.limitDriven - back) : 0);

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
    final before = _c.reports.all;
    final ok = kmh == null ? _limit.startRoadworks() : _limit.setRoadworks(kmh);
    if (!ok) return;
    final made = _c.reports.openRoadworks;
    remember(() async {
      if (open != null) {
        _c.reports.setRoadworksLimit(kmhBefore);
      } else if (before.where((r) => r.id == made?.id).firstOrNull case final known?) {
        _c.reports.revert(known);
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
  AheadResult roadworksAhead(int meters, {DateTime? spokenAt, int? kmh, String heard = '', DateTime? when}) {
    final me = _c.me;
    if (me == null) return AheadResult.none;
    final works = _c.reporter.works;
    final route = _c.engine?.route;
    final before = _c.reports.all;
    final made = works.announce(
      meters,
      _c.limits.drivenSince(spokenAt),
      route: route,
      along: _c.along,
      here: me,
      kmh: kmh,
    );
    // The limit of the roadworks holds from their place on, like a limit said ahead.
    final limit = kmh == null ? null : _plan(PlanKind.limit, meters, spokenAt, me, kmh: kmh, heard: heard, when: when);
    final known = before.where((r) => r.id == made?.id).firstOrNull;
    if (known == null) _c.tripInputs.add(TripKind.works, made?.position ?? me, _c.heading, ref: made?.id);
    if (made == null) {
      remember(() async {
        works.cancelNote();
        if (limit != null) _c.limits.plans.remove(limit.id);
      });
      return AheadResult.noted;
    }
    remember(() async {
      known == null ? _c.reports.remove(made.id) : _c.reports.revert(known);
      if (limit != null) _c.limits.plans.remove(limit.id);
    });
    return AheadResult.marked;
  }

  /// "Baustelle weg": the nearest remembered roadworks at the car, with the
  /// limit they were saved with, disappear. False if there are none.
  bool roadworksGone() {
    final me = _c.me;
    if (me == null) return false;
    final r = _c.reports.nearestWorks(
      me,
      _c.speed > 1 ? _c.heading : null,
      freshFor: SpeedWatchRemove.freshFor,
      lookBehind: (_c.speed * SpeedWatchRemove.lookBackSeconds).clamp(150, SpeedWatchRemove.lookBackMost),
    );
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

  /// Runs [input]; what it enters was heard as [sentence].
  Future<void> heardFrom(String sentence, Future<void> Function() input) =>
      _c.tripInputs.heardFrom(sentence.trim(), input);

  /// Told when a sentence with a command word was not understood: the text,
  /// the place where the driver began to speak and the time. The trip log
  /// takes it (TripInputs.unclear).
  void Function(String heard, LatLng at, double? bearing, DateTime when)? onUnclear;

  void unclear(String heard, DateTime when, {DateTime? spokenAt}) {
    final here = this.here(0, spokenAt: spokenAt);
    if (here != null) onUnclear?.call(heard, here.at, here.bearing, when);
  }

  /// True while a route leads the car.
  bool get hasRoute => _c.engine != null;

  /// "Ampel voraus" without metres: the next junction of the route, else 100 m.
  int defaultAhead() {
    final j = _c.ahead.junctionHint;
    return j == null ? 100 : j.distance.round().clamp(30, 5000);
  }

  /// The place [meters] ahead on the route, counted from where the driver
  /// spoke; null without a route or if it ends before.
  ({LatLng at, double? bearing})? routePointAhead(int meters, {DateTime? spokenAt}) {
    final route = _c.engine?.route;
    if (route == null) return null;
    final target = math.max(_c.along - _c.limits.drivenSince(spokenAt) + meters, _c.along + 5);
    if (target > route.lineLength - 10) return null;
    LatLng at(double m) => pointAlong(route.points, route.cumulative, m);
    return (at: at(target), bearing: bearingDegrees(at(target - 8), at(target + 8)));
  }

  /// A limit, the town or signs [meters] ahead: made when the car gets there,
  /// not before ("Tempo 70 in 300 Meter"). Null without a position.
  AheadPlan? planAhead(
    PlanKind kind,
    int meters, {
    int? kmh,
    TimeWindow? window,
    List<SignKind> signs = const [],
    DateTime? spokenAt,
    String heard = '',
    DateTime? when,
  }) {
    final me = _c.me;
    if (me == null) return null;
    final plan = _plan(kind, meters, spokenAt, me, kmh: kmh, window: window, signs: signs, heard: heard, when: when);
    remember(() async => _c.limits.plans.remove(plan.id));
    return plan;
  }

  AheadPlan _plan(
    PlanKind kind,
    int meters,
    DateTime? spokenAt,
    LatLng me, {
    int? kmh,
    TimeWindow? window,
    List<SignKind> signs = const [],
    String heard = '',
    DateTime? when,
  }) {
    final plans = _c.limits.plans;
    plans.onArrive ??= _arrived;
    plans.onLost ??= _lost;
    final said = here(0, spokenAt: spokenAt);
    return plans.add(
      kind,
      meters,
      driven: _c.limits.drivenSince(spokenAt),
      kmh: kmh,
      window: window,
      signs: signs,
      onRoute: _c.engine != null,
      at: me,
      heard: heard,
      said: said?.at,
      saidBearing: said?.bearing,
      when: when,
    );
  }

  /// An announcement that never came to its place goes to the trip log with
  /// what was heard and where the driver began to speak.
  void _lost(AheadPlan p) {
    final at = p.said, when = p.when;
    if (at != null && when != null) onUnclear?.call(p.heard, at, p.saidBearing, when);
  }

  void _arrived(AheadPlan p, LatLng at, double? heading) =>
      unawaited(_c.tripInputs.heardFrom(p.heard, () => _make(p, at, heading)));

  Future<void> _make(AheadPlan p, LatLng at, double? heading) async {
    switch (p.kind) {
      case PlanKind.limit:
        _limit.setLimit(p.kmh!, toggle: false, window: p.window);
      case PlanKind.liftLimit:
        _limit.setLimit(liftSign, toggle: false);
      case PlanKind.town:
        _c.limits.startTown();
      case PlanKind.townEnd:
        _c.limits.endTown();
      case PlanKind.signs:
        await _c.game.add(p.signs, at, heading);
    }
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
