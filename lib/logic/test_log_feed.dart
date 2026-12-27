import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../services/error_trace.dart';
import '../services/map_tiles.dart';
import 'navi_controller.dart';
import 'test_log.dart';

/// The controller of the app, with the test log listening to it.
NaviController loggedController() {
  final c = NaviController();
  TestLogFeed(c, TestLog.instance);
  return c;
}

/// Writes the drive into the test log: the way, the route, the limit in force
/// and what was shown to the driver; at the start and at the end what is saved.
class TestLogFeed {
  /// The saved things that a drive changes.
  static const kept = ['own_trails', 'town_gates', 'road_reports', 'sign_game', 'trip_inputs'];

  final NaviController _c;
  final TestLog _log;
  LatLng? _at;
  String? _banner;
  RouteResult? _route;
  bool _driving = false;
  bool _logging = false;
  (int?, bool)? _limit;

  TestLogFeed(this._c, this._log) {
    _c.addListener(_feed);
    _log.addListener(_feed);
    _log.load();
    ErrorTrace.sink = _log.error;
  }

  void _feed() {
    if (_c.isDisposed) return _log.removeListener(_feed);
    if (!_log.on) {
      _logging = false;
      return;
    }
    if (!_logging) {
      _logging = true;
      _at = _banner = _route = _limit = null;
      _driving = false;
    }
    final driving = _c.navigating || _c.free.active;
    if (driving != _driving) {
      _driving = driving;
      _log.add(driving ? 'drive' : 'drive end', {'navigating': _c.navigating});
      _snapshot();
    }
    _position();
    final limit = (_c.limits.shownLimit, _c.limits.inTown);
    if (limit != _limit) {
      _limit = limit;
      _log.add('limit', {'kmh': limit.$1, 'town': limit.$2, 'own': _c.limits.own.active});
    }
    final banner = _c.mic.banner;
    if (banner != _banner) {
      _banner = banner;
      if (banner != null) _log.add('banner', {'text': banner});
    }
    final route = _c.engine?.route;
    if (!identical(route, _route)) {
      _route = route;
      if (route != null) {
        _log.add('route', {
          'line': [for (final p in route.points) _point(p)],
        });
      }
    }
  }

  void _position() {
    final me = _c.me;
    if (me == null || me == _at) return;
    _at = me;
    _log.add('at', {
      'p': _point(me),
      'kmh': (_c.speed * 3.6).round(),
      'dir': _c.heading?.round(),
      if (!_c.follow) 'moved': true, // the map was moved by hand
      if (MapTiles.missing.value) 'coarse': true,
      if (_c.navigating) 'along': _c.along.round(),
    });
  }

  Future<void> _snapshot() async {
    final p = await SharedPreferences.getInstance();
    _log.add('saved', {for (final k in kept) k: ?p.get(k)});
  }

  static List<double> _point(LatLng p) => [
    double.parse(p.latitude.toStringAsFixed(6)),
    double.parse(p.longitude.toStringAsFixed(6)),
  ];
}
