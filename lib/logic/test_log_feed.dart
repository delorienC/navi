import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../services/error_trace.dart';
import '../services/map_tiles.dart';
import 'battery_watch.dart';
import 'camera_watch.dart';
import 'listed_spots.dart';
import 'navi_controller.dart';
import 'test_log.dart';

/// The controller of the app, with the test log, the battery watch and the camera test listening to it.
NaviController loggedController() {
  final c = NaviController();
  TestLogFeed(c, TestLog.instance);
  BatteryWatch.instance.attach(c);
  CameraWatch.instance.attach(c);
  return c;
}

/// Writes the drive into the test log: the way, the route, the limit in force,
/// the signs ahead with their distance and what was shown to the driver; at the start and at the end what is saved.
class TestLogFeed {
  /// The saved things that a drive changes.
  static const kept = ['own_trails', 'town_gates', 'road_reports', 'sign_game', 'trip_inputs'];

  final NaviController _c;
  final TestLog _log;
  LatLng? _at;
  int? _kmh;
  String? _banner;
  RouteResult? _route;
  bool _driving = false;
  bool _logging = false;
  (int?, bool)? _limit;
  (int, int, bool)? _limitAhead;
  List<String> _signs = const [];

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
      _at = _banner = _route = _limit = _limitAhead = null;
      _driving = false;
      _signs = const [];
    }
    final driving = _c.navigating || _c.free.active;
    if (driving != _driving) {
      _driving = driving;
      _log.add(driving ? 'drive' : 'drive end', {'navigating': _c.navigating});
      _snapshot();
    }
    _position();
    _signsAhead();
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
    final kmh = (_c.speed * 3.6).round();
    if (me == null || (me == _at && kmh == _kmh)) return;
    _at = me;
    _kmh = kmh;
    _log.add('at', {
      'p': _point(me),
      'kmh': kmh,
      'acc': _c.accuracy.round(), // how sure the GPS was (m)
      'dir': _c.heading?.round(),
      if (!_c.follow) 'moved': true, // the map was moved by hand
      if (MapTiles.missing.value) 'coarse': true,
      if (_c.navigating) 'along': _c.along.round(),
    });
  }

  /// The list of signs, whenever a distance in it changes: the limit ahead and
  /// the nearest signs (less than 0: passed). Lines of their own, because the
  /// place is known before the list has counted on.
  void _signsAhead() {
    final l = _c.ahead.listed;
    final limit = l == null ? null : (l.kmh, l.left.round(), l.own);
    if (limit != _limitAhead) {
      _limitAhead = limit;
      _log.add('limit_ahead', limit == null ? const {} : {'kmh': limit.$1, 'm': limit.$2, 'own': limit.$3});
    }
    final signs = [
      for (final spot in listedSpots(_c, 2))
        for (final s in spot.signs) '${s.kind.name} ${(spot.behind ? -spot.meters : spot.meters).round()}',
    ];
    if (signs.join() == _signs.join()) return;
    _signs = signs;
    _log.add('signs_ahead', {'list': signs});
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
