import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/routing_service.dart';
import '../services/way_store.dart';
import 'route_slice.dart';

/// The way back, saved on the phone when a navigation starts: the route from
/// the destination to the place where the drive began. With no network it is
/// used for a new destination near that way. One file, replaced each time.
class ReturnRoutes {
  static const _file = 'return_route.json';

  /// How far from the saved way the car may be to use it ("on it").
  static const onRouteWithin = 250.0;

  /// How far from the saved way (or from where the drive began) the new
  /// destination may be.
  static const destinationWithin = 400.0;
  static const nearStartWithin = 1500.0;

  /// The new destination must be at least this far ahead on the saved way.
  static const minAhead = 100.0;

  /// Tests put their own folder here (nothing else sets it).
  static WayDir? overrideDir;

  final WayDir? _dir;
  RouteResult? _route;
  bool _loaded = false;

  /// Memory only if [dir] is null (tests).
  ReturnRoutes([this._dir]);

  /// With network the way back of [navigated] is asked for once and saved (for
  /// a dead spot on the way home).
  Future<void> saveBack(RoutingService router, RouteResult navigated, TravelMode mode) async {
    try {
      final back =
          await router.route(navigated.points.last, navigated.points.first, mode: mode, alternatives: false);
      // A route of the phone can be calculated again; keep a saved one.
      if (!back.first.offline) await save(back.first);
    } catch (_) {
      // without network nothing is saved; the old one stays
    }
  }

  /// A route from [from] (the destination of the drive) back to where the
  /// drive began is saved; an older one is replaced.
  Future<void> save(RouteResult route) async {
    _route = route;
    _loaded = true;
    final dir = _dir;
    if (dir == null) return;
    try {
      await dir.write(_file, jsonEncode(route.toJson()));
    } catch (_) {
      // saving is a bonus
    }
  }

  Future<RouteResult?> _read() async {
    if (_loaded) return _route;
    _loaded = true;
    final dir = _dir;
    if (dir == null) return null;
    try {
      final text = await dir.read(_file);
      if (text == null) return null;
      _route = RouteResult.fromJson((jsonDecode(text) as Map).cast<String, dynamic>());
    } catch (_) {
      _route = null; // a broken file counts as none
    }
    return _route;
  }

  /// The saved way as a route from [me] to [target], or null if there is none
  /// that fits: same travel [mode], the car on it, the target near it and
  /// ahead. The result is marked as saved.
  Future<RouteResult?> pick(LatLng me, LatLng target, TravelMode mode) async {
    final saved = await _read();
    if (saved == null || saved.mode != mode) return null;
    final here = projectOnLine(me, saved.points, saved.cumulative);
    if (here.offset > onRouteWithin) return null;
    final end = saved.lineLength;
    final there = projectOnLine(target, saved.points, saved.cumulative);
    double? to;
    if (there.offset <= destinationWithin) {
      to = there.along;
    } else if (distanceMeters(target, saved.points.last) <= nearStartWithin) {
      to = end;
    }
    if (to == null || to < here.along + minAhead) return null;
    return sliceRoute(saved, here.along, to).asStored();
  }
}
