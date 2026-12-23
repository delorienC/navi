import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/overpass_service.dart';
import '../services/geo_math.dart';
import '../services/own_trail.dart';
import '../services/road_class.dart';
import '../services/route_speed_limits.dart';
import '../services/speed_limit.dart';
import '../services/storage_service.dart';
import '../services/town_gate.dart';
import 'back_track.dart';
import 'game/road_sign.dart';
import 'game/sign_kind.dart';
import 'lift_sign.dart';
import 'ahead_plans.dart';
import 'ahead_tracker.dart';
import 'limit_turn.dart';
import 'open_trail.dart';
import 'own_limit.dart';
import 'own_marks.dart';
import 'remembered_limits.dart';
import 'time_window.dart';
import 'town_gate_detector.dart';
import 'town_leave.dart';
import 'trail_cover.dart';
import 'turn_detector.dart';

part 'speed_watch_back.dart';
part 'speed_watch_free.dart';
part 'speed_watch_replace.dart';
part 'speed_watch_review.dart';
part 'speed_watch_trails.dart';
part 'speed_watch_gates.dart';
part 'speed_watch_hours.dart';
part 'speed_watch_length.dart';
part 'speed_watch_town.dart';

/// Is the own speed above the limit? A margin of 3 km/h switches it on and
/// only 1 km/h above the limit switches it off again, so it does not flicker.
bool isOverLimit({required double kmh, required int limit, required bool wasOver}) =>
    wasOver ? kmh > limit + 1 : kmh > limit + 3;

/// The speed limit of the road, for the display while driving by car: the one
/// from OpenStreetMap, or the one the driver set with a sign ([own]).
class SpeedWatch {
  /// Limits and signs announced ahead; they hold from their place on.
  final plans = AheadPlans();

  /// A saved own limit older than this is not taken up again.
  static const restoreWindow = Duration(hours: 1);

  final OverpassService _service;
  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  final void Function(LatLng at, SpeedLimit own, SpeedLimit map, TimeWindow? window)? _onOwnSet;
  final void Function()? _onOwnCleared;
  final void Function(int kmh)? _onReplaced;
  late final OwnLimit own;

  /// Told when the driver marked a town border, or moved one.
  void Function(TownGate gate, bool inward)? onGate;
  void Function(LatLng from, LatLng to)? onGateMoved;

  RouteResult? _route;
  RouteSpeedLimits? _limits;
  SpeedLimit _osm = SpeedLimit.unknown;
  RoadClass _roadClass = RoadClass.rural;
  bool _guessedClass = false;
  double _speedMs = 0;
  bool _over = false;
  LatLng? _pos;
  RoadClass? _guess;
  OpenTrail? _trail;
  List<OwnTrail> _saved = const [];
  double _lastAlong = 0;
  bool _town = false, _free = false;
  final _turns = TurnDetector();
  int? _turnSign;
  List<OwnTrail> _freeTrails = const [];
  OwnTrail? _freeActive;
  List<TownGate> _gates = const [];
  final _detector = TownGateDetector();
  final _leave = TownLeave();
  double? _heading;
  int _autoTownId = 0;
  bool _autoTownStarted = false;
  int _autoLiftId = -1;
  double? _since; // metres along the route where the own limit began
  bool _leftRoute = false;
  bool _held = false; // the own limit held at the last fix (hours)
  int? _length; // how far the own limit holds (m), from [_limitFrom] on
  double _limitFrom = 0, _odometer = 0, _savedAt = 0;
  LatLng? _lastFix;
  final _track = BackTrack();

  /// Where the driver said the limit of this stretch, for "minus" after it.
  ({OpenTrail trail, LatLng at})? _spoken;
  final _cover = CoverState();
  late final LiftSign _lift = LiftSign(_now);

  // Own limits from earlier drives on this route; each is set once per drive.
  List<RememberedStretch> _remembered = const [];
  RememberedStretch? _fromMemory;
  final _used = <String>{}; // the stretches set, by their saved form

  SpeedWatch(
    this._service, {
    StorageService? storage,
    DateTime Function()? now,
    void Function()? onChange,
    void Function(LatLng at, SpeedLimit own, SpeedLimit map, TimeWindow? window)? onOwnSet,
    void Function()? onOwnCleared,
    void Function(int kmh)? onReplaced,
  })  : _storage = storage ?? StorageService(),
        _now = now ?? DateTime.now,
        _onOwnSet = onOwnSet, // ignore: prefer_initializing_formals
        _onOwnCleared = onOwnCleared, // ignore: prefer_initializing_formals
        _onReplaced = onReplaced, // ignore: prefer_initializing_formals
        _onChange = onChange ?? (() {}) {
    own = OwnLimit(_now);
  }

  /// The limit in force: the own one if set, else the one from OpenStreetMap.
  SpeedLimit get limit => own.limit ?? _osm;

  /// Limit in km/h to show, null shows nothing (unknown, none, conditional).
  int? get shownLimit => limit.kind == SpeedLimitKind.value && limit.showable ? limit.kmh : null;

  bool get over => _over;

  /// The hours of the own limit while it holds, else null.
  TimeWindow? get shownWindow => own.holds ? own.window : null;

  /// The time the limits go by (hours of a limit).
  DateTime get clock => _now();

  /// The loaded roads of the current route, null without a car route.
  RouteSpeedLimits? get routeLimits => _limits;

  /// Own limits of earlier drives on this route.
  List<RememberedStretch> get remembered => _remembered;

  /// The own limits to show as signs on the map: the saved stretches and the
  /// one in force now, each at its start.
  List<OwnMark> get marks {
    final t = _trail;
    final marks = ownMarks(_saved, currentFrom: t?.from, currentKmh: own.active ? t?.kmh : null, currentWindow: t?.window);
    // The town's 50 and its end are shown by the town sign at the border.
    return [
      for (final m in marks)
        if (!((m.kmh == SpeedWatchTown.townKmh || m.kmh < 0) &&
            _gates.any((g) => distanceMeters(g.at, m.at) <= SpeedWatchGates.markHides)))
          m,
    ];
  }

  /// Reads the saved stretches from the device, e.g. when the app starts.
  Future<void> loadMarks() async {
    _saved = await _storage.ownTrails();
    _gates = await _storage.townGates();
    _onChange();
  }

  Future<void> _afterStorage(Future<void> done) async {
    await done;
    await loadMarks();
  }

  /// Forgets a saved stretch at once on the map and on the device.
  void _forget(OwnTrail t) {
    _saved = [for (final s in _saved) if (!sameStretch(s, t)) s];
    unawaited(_afterStorage(_storage.removeOwnTrail(t)));
  }

  /// "Ortschaft" holds: the 50 stands for the town, not for one stretch.
  bool get inTown => _town;

  /// The lifting sign shows for a short time after the own limit ended, while
  /// the map has no value.
  bool get showsLiftSign => _lift.showing && shownLimit == null;

  /// Changes with every ending, so the sign starts afresh.
  int get liftId => _lift.id;

  /// The limit read from OpenStreetMap, whatever the driver has set.
  SpeedLimit get osm => _osm;

  /// Class of the road being driven, which decides the signs offered.
  RoadClass get roadClass => _roadClass;

  /// True if [roadClass] is only guessed from the speed.
  bool get roadClassGuessed => _guessedClass;

  /// True while signs can be tapped: driving by car with limits loading.
  bool get signsAvailable => _limits != null;

  /// Starts loading for [route]; limits of OpenStreetMap only fit cars. An own
  /// limit stays through a new route; after a restart a saved one is taken up.
  void start(RouteResult route) {
    _cancel();
    _free = false;
    _turns.reset();
    _since = null; // the new route measures from its own start
    _lastAlong = 0;
    _leftRoute = false;
    if (route.mode != TravelMode.car) return;
    _route = route;
    _detector.reset();
    unawaited(_storage.townGates().then((g) {
      if (_gates.isEmpty) _gates = g;
    }));
    final limits = RouteSpeedLimits(route.points, service: _service);
    _limits = limits;
    unawaited(limits.load());
    if (!own.active) unawaited(_restore());
    unawaited(_loadRemembered(route));
  }

  /// [heading] must be null when standing still; [along] is the distance
  /// driven along the route, for the road number when OSM has no road.
  void update(LatLng position, double? heading, double speedMs, {double along = 0}) {
    final limits = _limits;
    if (limits == null) return;
    _speedMs = speedMs;
    _osm = limits.update(position, heading);
    final driven = _pos == null ? 0.0 : distanceMeters(_pos!, position);
    _pos = position;
    _track.add(position, _now());
    _heading = heading;
    final gated = _passGates(position, heading);
    final ran = _countLength(position, speedMs);
    final r = _route;
    if (_free || _leftRoute) limits.follow(position, _now());
    final known = limits.roadClass ?? (r == null || _leftRoute ? null : roadClassFromSteps(r.steps, along));
    _roadClass = known ?? _guessed();
    _guessedClass = known == null;
    final left = _leaveTown(driven, known);
    if (own.liftOver(_osm)) {
      own.clear(); // a lifted limit holds no value: the map speaks again
      _ended(position);
    }
    final remembered = _free || r == null ? _applyFreeMemory(position, heading) : _applyMemory(along);
    if (own.active) _trail?.record(position);
    _replaceOld();
    final holds = own.holds, hoursChanged = holds != _held; // the clock reached a border
    _held = holds;
    _lastAlong = along;
    final freeMode = _route == null || _leftRoute;
    final freeTurn = freeMode && _freeTurn(position, speedMs, heading);
    final turned = own.active && (freeMode ? freeTurn && _turnEnds(position) : _endOnTurn(along));
    _refresh();
    plans.feed(position, speedMs, heading);
    if (remembered || turned || gated || left || hoursChanged || ran || _length != null || plans.isNotEmpty) _onChange();
  }

  /// The own limit ends by itself when the car has passed a turn, an exit, a
  /// ramp or a roundabout of the route that lay ahead when the limit began.
  /// Nothing is said. Returns true if it ended.
  bool _endOnTurn(double along) {
    final route = _route;
    if (route == null) return false;
    final since = _since ??= along;
    final step = passedTurn(route.steps, since, along);
    if (step == null) return false;
    return _turnEnds(step.maneuver.location, step: step.maneuver);
  }

  /// Ends the own limit without a tap: the stretch closes at [at].
  void _endBy(LatLng? at) {
    own.clear();
    _lift.show();
    _ended(at);
  }

  /// The route says whether the car is off it. Leaving the route (turning
  /// differently from the route) ends the own limit once; it is not looked
  /// at again until the car is back on a route.
  void onRouteState({required bool offRoute}) {
    if (!offRoute) {
      _leftRoute = false;
      return;
    }
    if (_leftRoute) return;
    _leftRoute = true;
    if (!own.active || !_turnEnds(_pos)) return;
    _refresh();
    _onChange();
  }

  /// The driver taps a sign ([liftSign] for lifting).
  void tapSign(int sign, {TimeWindow? window}) {
    if (_limits == null || (window == null && _townTap(sign))) return;
    final before = own.sign, hours = own.window;
    if (!own.tap(sign, _osm, window: window)) return;
    final moved = own.sign != before || own.window != hours;
    final memory = _fromMemory;
    if (memory != null && moved) {
      _fromMemory = null;
      // Switched off: the stretch is forgotten. Another sign: saved anew.
      if (!own.active) _forget(memory.trail);
    }
    if (moved) {
      _trail?.length = null; // replaced: the stretch ends where it was driven to
      if (before != null) _closeTrail(_pos);
      _forgetLength();
      _since = own.active ? _lastAlong : null;
      if (own.sign == liftSign) _lift.show();
      if (own.active) _openTrail();
      final at = _pos, set = own.setLimit;
      if (at != null && set != null) _onOwnSet?.call(at, set, _osm, own.window); // for OpenStreetMap
      if (!own.active) _onOwnCleared?.call(); // switched off by the driver: taken back
    }
    if (own.active) {
      unawaited(_save());
    } else {
      _ended(_pos);
    }
    _townAfterTap(before);
    _refresh();
    _onChange();
  }

  /// Switches the own limit off, whatever it shows .
  void release() {
    if (!own.active) return;
    final memory = _fromMemory;
    _fromMemory = null;
    if (memory != null) _forget(memory.trail);
    _trail?.length = null;
    own.clear();
    _onOwnCleared?.call();
    _ended(_pos);
    if (_town) _setTown();
    _refresh();
    _onChange();
  }

  Future<void> _save() async {
    final limit = own.setLimit, sign = own.sign;
    if (limit == null || sign == null) return;
    await _storage.setOwnLimit(sign, limit.kmh ?? -1, _now(), window: own.window);
  }

  Future<void> _restore() async {
    final saved = await _storage.ownLimit();
    if (saved == null || _limits == null || own.active) return;
    if (_now().difference(saved.savedAt) > restoreWindow) return;
    own.restore(saved.sign,
        saved.sign == liftSign || saved.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(saved.kmh),
        window: saved.window);
    _openTrail(from: null);
    await _restoreLength(saved.sign);
    _refresh();
    _onChange();
  }

  /// Recomputes the warning.
  void _refresh() {
    final shown = shownLimit;
    _over = shown != null && isOverLimit(kmh: _speedMs * 3.6, limit: shown, wasOver: _over);
  }

  RoadClass _guessed() => _guess = guessRoadClass(_speedMs * 3.6, _guess);

  void _cancel() {
    _limits?.cancel();
    _limits = null;
    _route = null;
    _osm = SpeedLimit.unknown;
    _over = false;
  }

  /// Leaves the app: nothing is forgotten, a saved own limit stays.
  void dispose() => _cancel();

  /// The navigation ends: the own limit is forgotten too.
  void stop() {
    _town = _free = false;
    _leave.reset();
    _turns.reset();
    _freeActive = null;
    _detector.reset();
    final had = own.active;
    final at = _pos;
    _cancel();
    own.clear();
    if (had) _ended(at);
    _pos = _lastFix = null;
    _length = null;
    _guess = null;
    _remembered = const [];
    _fromMemory = null;
    _used.clear();
  }
}
