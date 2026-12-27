import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../../route_scenes.dart';
import '../geo_math.dart';
import '../parking.dart';
import '../roundabout_angle.dart';
import '../scenery.dart';

/// Says of the sights of a route on which side they are and whether one can
/// stop there. All from the map; what it does not tell stays open.
class SightStops {
  final Scenery scenery;
  final ParkingFile? _parking;
  SightStops(this.scenery, Uint8List? parking) : _parking = parking == null ? null : ParkingFile(parking);

  /// A castle over a river is seen from this far (m).
  static const farthest = 1500.0;

  /// Between the road and the water, on the water, and from there to the castle.
  static const _toWater = 350.0, _leastWater = 120.0, _fromWater = 900.0;

  /// A car park this near (m) to a place is at it; as far one walks to it.
  static const atIt = 100.0, _walk = 800.0, _walkInTown = 600.0;

  /// Whether the car can halt right at [at].
  bool haltAt(LatLng at) => _parking?.near(at, atIt).any((p) => p.$1.kind != ParkingKind.motorbike) ?? false;

  /// Whether [s] may be seen from a road: nothing high stands around it. A
  /// view counts if one can halt there, an old town never.
  bool open(Sight s) => switch (s.kind) {
    SightKind.town => false,
    SightKind.view => haltAt(s.at),
    _ => !_hides.contains(scenery.land((s.at.latitude * 1e5).round(), (s.at.longitude * 1e5).round())),
  };

  /// Seen from the road at most so far off (m), with nothing high in between.
  static const _seen = 400.0;
  static const _hides = {Land.forest, Land.built, Land.industry};

  Iterable<(double, Land)> _between(LatLng a, LatLng b) sync* {
    final far = distanceMeters(a, b), n = math.max(1, (far / 25).ceil());
    for (var i = 0; i <= n; i++) {
      final lat = a.latitude + (b.latitude - a.latitude) * i / n,
          lon = a.longitude + (b.longitude - a.longitude) * i / n;
      yield (far * i / n, scenery.land((lat * 1e5).round(), (lon * 1e5).round()));
    }
  }

  /// Whether a river lies between [road] and [castle], the road beside it.
  bool across(LatLng road, LatLng castle) {
    double? first, last;
    var water = 0;
    for (final (m, land) in _between(road, castle)) {
      if (land != Land.water) continue;
      first ??= m;
      last = m;
      water++;
    }
    return first != null &&
        _waterTowards(road, castle, 1) > _waterTowards(road, castle, -1) &&
        first <= _toWater &&
        water * 25 >= _leastWater &&
        distanceMeters(road, castle) - last! <= _fromWater;
  }

  /// How much water lies within 400 m of [road] towards [place], or away from
  /// it with [sign] -1. The cells of the land are coarse: on a road by the river
  /// a castle on its own bank may lie in one of water as well, but then the
  /// river is on the other side of the road.
  int _waterTowards(LatLng road, LatLng place, int sign) {
    final k = sign * 400 / math.max(1, distanceMeters(road, place));
    final end = LatLng(
      road.latitude + (place.latitude - road.latitude) * k,
      road.longitude + (place.longitude - road.longitude) * k,
    );
    return _between(road, end).where((p) => p.$2 == Land.water).length;
  }

  /// [scenes] with side and stop of every sight on [route].
  RouteScenes on(RouteResult route, RouteScenes scenes) {
    final sun = scenes.sun;
    return RouteScenes(
      sun: sun == null ? null : (rise: sun.rise, at: sun.at, view: placed(route, sun.view)),
      sights: [for (final s in scenes.sights) placed(route, s)],
      lands: scenes.lands,
      country: scenes.country,
      night: scenes.night,
      moonlit: scenes.moonlit,
    );
  }

  SightOnWay placed(RouteResult r, SightOnWay s) {
    final foot = pointAlong(r.points, r.cumulative, s.along), off = distanceMeters(foot, s.at);
    bool? right;
    if (off >= 25 && s.kind != SightKind.town) {
      final way = bearingDegrees(
        pointAlong(r.points, r.cumulative, math.max(0, s.along - 30)),
        pointAlong(r.points, r.cumulative, math.min(r.cumulative.last, s.along + 30)),
      );
      right = turnAngle(way, bearingDegrees(foot, s.at)) > 0;
    }
    return SightOnWay(
      kind: s.kind,
      name: s.name,
      at: s.at,
      along: s.along,
      across: s.across,
      right: right,
      stop: _stop(s, foot, off),
    );
  }

  SightStop? _stop(SightOnWay s, LatLng foot, double off) {
    if (s.across) return SightStop.pass;
    if ((s.kind == SightKind.castle || s.kind == SightKind.monument) &&
        off <= _seen &&
        !_between(foot, s.at).any((p) => _hides.contains(p.$2))) {
      return SightStop.pass;
    }
    final reach = s.kind == SightKind.town ? _walkInTown : _walk;
    final near = _parking?.near(s.at, reach).where((p) => p.$1.kind != ParkingKind.motorbike).firstOrNull;
    if (near == null) return null;
    return near.$2 <= atIt && s.kind != SightKind.town ? SightStop.halt : SightStop.walk;
  }
}
