import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/overpass_service.dart';
import '../services/road_class.dart';
import '../services/route_speed_limits.dart';
import '../services/speed_limit.dart';
import '../services/storage_service.dart';
import 'own_limit.dart';

/// Is the own speed above the limit? A margin of 3 km/h switches it on and
/// only 1 km/h above the limit switches it off again, so it does not flicker.
bool isOverLimit({required double kmh, required int limit, required bool wasOver}) =>
    wasOver ? kmh > limit + 1 : kmh > limit + 3;

/// The speed limit of the road, for the display while driving by car: the one
/// from OpenStreetMap, or the one the driver set with a sign ([own]).
class SpeedWatch {
  /// A saved own limit older than this is not taken up again.
  static const restoreWindow = Duration(hours: 12);

  final OverpassService _service;
  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  late final OwnLimit own;

  RouteResult? _route;
  RouteSpeedLimits? _limits;
  SpeedLimit _osm = SpeedLimit.unknown;
  RoadClass _roadClass = RoadClass.rural;
  double _speedMs = 0;
  bool _over = false;
  Timer? _blinkTimer;

  SpeedWatch(
    this._service, {
    StorageService? storage,
    DateTime Function()? now,
    void Function()? onChange,
    Duration blinkFor = const Duration(seconds: 10),
  })  : _storage = storage ?? StorageService(),
        _now = now ?? DateTime.now,
        _onChange = onChange ?? (() {}) {
    own = OwnLimit(_now, blinkFor: blinkFor);
  }

  /// The limit in force: the own one if set, else the one from OpenStreetMap.
  SpeedLimit get limit => own.limit ?? _osm;

  /// Limit in km/h to show, null shows nothing (unknown, none, conditional).
  int? get shownLimit => limit.kind == SpeedLimitKind.value && limit.showable ? limit.kmh : null;

  bool get over => _over;

  /// The limit read from OpenStreetMap, whatever the driver has set.
  SpeedLimit get osm => _osm;

  /// Class of the road being driven, which decides the signs offered.
  RoadClass get roadClass => _roadClass;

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
  }

  /// [heading] must be null when standing still; [along] is the distance
  /// driven along the route, for the road number when OSM has no road.
  void update(LatLng position, double? heading, double speedMs, {double along = 0}) {
    final limits = _limits;
    if (limits == null) return;
    _speedMs = speedMs;
    _osm = limits.update(position, heading);
    _roadClass = limits.roadClass ?? roadClassFromSteps(_route!.steps, along);
    final had = own.active;
    own.observe(_osm);
    if (had && !own.active) unawaited(_storage.clearOwnLimit());
    _refresh();
  }

  /// The driver taps a sign ([liftSign] for lifting).
  void tapSign(int sign) {
    if (_limits == null || !own.tap(sign, _roadClass, _osm)) return;
    unawaited(_save());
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
    own.restore(saved.sign, saved.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(saved.kmh));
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
          unawaited(_storage.clearOwnLimit());
          _refresh();
          _onChange();
        }
      });
    }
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
  void dispose() => _cancel();

  /// The navigation ends: the own limit is forgotten too.
  void stop() {
    _cancel();
    own.clear();
    unawaited(_storage.clearOwnLimit());
  }
}
