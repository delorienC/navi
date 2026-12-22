import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/overpass_service.dart';
import '../services/own_trail.dart';
import '../services/road_class.dart';
import '../services/route_speed_limits.dart';
import '../services/speed_limit.dart';
import '../services/storage_service.dart';
import 'lift_sign.dart';
import 'limit_turn.dart';
import 'open_trail.dart';
import 'own_limit.dart';
import 'own_marks.dart';
import 'remembered_limits.dart';

part 'speed_watch_town.dart';

/// Is the own speed above the limit? A margin of 3 km/h switches it on and
/// only 1 km/h above the limit switches it off again, so it does not flicker.
bool isOverLimit({required double kmh, required int limit, required bool wasOver}) =>
    wasOver ? kmh > limit + 1 : kmh > limit + 3;

/// The speed limit of the road, for the display while driving by car: the one
/// from OpenStreetMap, or the one the driver set with a sign ([own]).
class SpeedWatch {
  /// A saved own limit older than this is not taken up again.
  static const restoreWindow = Duration(hours: 1);

  final OverpassService _service;
  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  final void Function(LatLng at, SpeedLimit own, SpeedLimit map)? _onOwnSet;
  final void Function()? _onOwnCleared;
  late final OwnLimit own;

  RouteResult? _route;
  RouteSpeedLimits? _limits;
  SpeedLimit _osm = SpeedLimit.unknown;
  RoadClass _roadClass = RoadClass.rural;
  bool _guessedClass = false;
  double _speedMs = 0;
  bool _over = false;
  Timer? _blinkTimer;
  LatLng? _pos;
  LatLng? _blinkPos; // where the blinking began
  RoadClass? _guess;
  OpenTrail? _trail;
  List<OwnTrail> _saved = const [];
  double _lastAlong = 0;
  bool _town = false;
  double? _since; // metres along the route where the own limit began
  bool _leftRoute = false;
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
    void Function(LatLng at, SpeedLimit own, SpeedLimit map)? onOwnSet,
    void Function()? onOwnCleared,
    Duration blinkFor = const Duration(seconds: 10),
  })  : _storage = storage ?? StorageService(),
        _now = now ?? DateTime.now,
        _onOwnSet = onOwnSet, // ignore: prefer_initializing_formals
        _onOwnCleared = onOwnCleared, // ignore: prefer_initializing_formals
        _onChange = onChange ?? (() {}) {
    own = OwnLimit(_now, blinkFor: blinkFor);
  }

  /// The limit in force: the own one if set, else the one from OpenStreetMap.
  SpeedLimit get limit => own.limit ?? _osm;

  /// Limit in km/h to show, null shows nothing (unknown, none, conditional).
  int? get shownLimit => limit.kind == SpeedLimitKind.value && limit.showable ? limit.kmh : null;

  bool get over => _over;

  /// The loaded roads of the current route, null without a car route.
  RouteSpeedLimits? get routeLimits => _limits;

  /// Own limits of earlier drives on this route.
  List<RememberedStretch> get remembered => _remembered;

  /// The own limits to show as signs on the map: the saved stretches and the
  /// one in force now, each at its start.
  List<OwnMark> get marks {
    final t = _trail;
    return ownMarks(_saved, currentFrom: t?.from, currentKmh: own.active ? t?.kmh : null);
  }

  /// Reads the saved stretches from the device, e.g. when the app starts.
  Future<void> loadMarks() async {
    _saved = await _storage.ownTrails();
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
    if (route.mode != TravelMode.car) return;
    _route = route;
    final limits = RouteSpeedLimits(route.points, service: _service);
    _limits = limits;
    unawaited(limits.load());
    if (!own.active) unawaited(_restore());
    unawaited(_loadRemembered(route));
  }

  Future<void> _loadRemembered(RouteResult route) async {
    final trails = await _storage.ownTrails();
    if (_route != route) return;
    _remembered = rememberedStretches(route.points, route.cumulative, trails);
  }

  /// Sets the limit of a remembered stretch when it begins and takes it away
  /// at its end. Returns true if something changed.
  bool _applyMemory(double along) {
    final m = _fromMemory;
    if (m != null && !own.active) _fromMemory = null;
    if (m != null && own.active) {
      if (along <= m.end) return false;
      own.clear();
      _fromMemory = null;
      unawaited(_storage.clearOwnLimit());
      return true;
    }
    if (own.active) return false;
    for (final s in _remembered) {
      final key = s.trail.encode();
      if (_used.contains(key) || !s.contains(along)) continue;
      _used.add(key);
      _fromMemory = s;
      final t = s.trail;
      own.restore(t.sign, t.sign == liftSign || t.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(t.kmh));
      return true;
    }
    return false;
  }

  /// [heading] must be null when standing still; [along] is the distance
  /// driven along the route, for the road number when OSM has no road.
  void update(LatLng position, double? heading, double speedMs, {double along = 0}) {
    final limits = _limits;
    if (limits == null) return;
    _speedMs = speedMs;
    _osm = limits.update(position, heading);
    _pos = position;
    final known = limits.roadClass ?? roadClassFromSteps(_route!.steps, along);
    _roadClass = known ?? _guessed();
    _guessedClass = known == null;
    final had = own.active, wasBlinking = own.blinking;
    own.observe(_osm, road: known);
    if (!wasBlinking && own.blinking) _blinkPos = position;
    if (had && !own.active) {
      _town = false; // the map disagreed and the sign was not kept
      _ended(_blinkPos ?? position);
    }
    final remembered = _applyMemory(along);
    if (own.active) _trail?.record(position);
    _lastAlong = along;
    final turned = own.active && _endOnTurn(along);
    _townMotorway();
    if (own.active && own.sign == liftSign && own.blinking) {
      own.clear(); // a lifted limit holds no value to keep: the map now speaks
      _ended(position);
    }
    _refresh();
    if (remembered || turned) _onChange();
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
    return _turnEnds(step.maneuver.location);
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
  void tapSign(int sign) {
    if (_limits == null || _townTap(sign)) return;
    final before = own.sign;
    if (!own.tap(sign, _roadClass, _osm)) return;
    _blinkPos = null;
    final memory = _fromMemory;
    if (memory != null && own.sign != before) {
      _fromMemory = null;
      // Switched off: the stretch is forgotten. Another sign: saved anew.
      if (!own.active) _forget(memory.trail);
    }
    if (own.sign != before) {
      if (before != null) _closeTrail(_pos);
      _since = own.active ? _lastAlong : null;
      if (own.sign == liftSign) _lift.show();
      if (own.active) _openTrail();
      final at = _pos, set = own.limit;
      if (at != null && set != null) _onOwnSet?.call(at, set, _osm); // for OpenStreetMap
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

  /// Switches the own limit off, whatever it shows (also while it blinks).
  void release() {
    if (!own.active) return;
    final memory = _fromMemory;
    _fromMemory = null;
    if (memory != null) _forget(memory.trail);
    own.clear();
    _onOwnCleared?.call();
    _ended(_pos);
    if (_town) _setTown();
    _refresh();
    _onChange();
  }

  Future<void> _save() async {
    final limit = own.limit, sign = own.sign;
    if (limit == null || sign == null) return;
    await _storage.setOwnLimit(sign, limit.kmh ?? -1, _now());
  }

  Future<void> _restore() async {
    final saved = await _storage.ownLimit();
    if (saved == null || _limits == null || own.active) return;
    if (_now().difference(saved.savedAt) > restoreWindow) return;
    own.restore(saved.sign,
        saved.sign == liftSign || saved.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(saved.kmh));
    _openTrail(from: null);
    _refresh();
    _onChange();
  }

  /// Recomputes the warning and sets the timer that ends the blinking.
  void _refresh() {
    final shown = shownLimit;
    _over = shown != null && isOverLimit(kmh: _speedMs * 3.6, limit: shown, wasOver: _over);
    _blinkTimer?.cancel();
    _blinkTimer = null;
    if (own.blinking) {
      _blinkTimer = Timer(own.blinkLeft + const Duration(milliseconds: 50), () {
        if (own.tick()) {
          _town = false;
          _ended(_blinkPos ?? _pos);
          _refresh();
          _onChange();
        }
      });
    }
  }

  RoadClass _guessed() => _guess = guessRoadClass(_speedMs * 3.6, _guess);

  void _openTrail({LatLng? from}) {
    final sign = own.sign, limit = own.limit;
    if (sign == null || limit == null) return;
    _trail = OpenTrail(sign, limit.kmh ?? -1, _roadClass, from ?? _pos, _now());
  }

  /// Saves the stretch that ends at [at] on the device.
  void _closeTrail(LatLng? at) {
    final t = _trail;
    _trail = null;
    if (t == null) return;
    final saved = OwnTrail(
        sign: t.sign,
        kmh: t.kmh,
        roadClass: t.roadClass,
        from: t.from,
        to: at,
        startedAt: t.startedAt,
        endedAt: _now(),
        path: t.path);
    _saved = [for (final s in _saved) if (!sameStretch(s, saved)) s, saved];
    unawaited(_afterStorage(_storage.addOwnTrail(saved)));
  }

  /// The own limit is off: close its stretch and forget the saved value.
  void _ended(LatLng? at) {
    _since = null;
    _closeTrail(at);
    _blinkPos = null;
    unawaited(_storage.clearOwnLimit());
  }

  void _cancel() {
    _blinkTimer?.cancel();
    _blinkTimer = null;
    _limits?.cancel();
    _limits = null;
    _route = null;
    _osm = SpeedLimit.unknown;
    _over = false;
  }

  /// Leaves the app: nothing is forgotten, a saved own limit stays.
  void dispose() {
    _cancel();
  }

  /// The navigation ends: the own limit is forgotten too.
  void stop() {
    _town = false;
    final had = own.active;
    final at = _pos;
    _cancel();
    own.clear();
    if (had) _ended(at);
    _pos = null;
    _guess = null;
    _remembered = const [];
    _fromMemory = null;
    _used.clear();
  }
}
