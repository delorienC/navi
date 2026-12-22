import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'speed_way.dart';

/// The map cut into cells (about 1 km by 1 km). Road data is saved per cell,
/// so every route through a cell uses it, not only the route it was loaded for.
class WayCells {
  static const double _lat = 0.01;
  static const double _lon = 0.015;

  /// How far around the line roads are wanted, in degrees (about 25 m: a road
  /// further away is never matched, see SpeedWayIndex.maxOffset).
  static const double _reachLat = 0.00023;
  static const double _reachLon = 0.00036;

  static String keyOf(double lat, double lon) =>
      '${(lat / _lat).floor()}_${(lon / _lon).floor()}';

  /// South, west, north, east of a cell.
  static (double, double, double, double) bounds(String key) {
    final p = key.split('_');
    final y = int.parse(p[0]), x = int.parse(p[1]);
    return (y * _lat, x * _lon, (y + 1) * _lat, (x + 1) * _lon);
  }

  /// Every cell the line (and a margin around it) touches.
  static Set<String> along(List<LatLng> line) {
    final keys = <String>{};
    for (final p in _samples(line, 20)) {
      for (final dy in const [-_reachLat, 0.0, _reachLat]) {
        for (final dx in const [-_reachLon, 0.0, _reachLon]) {
          keys.add(keyOf(p.latitude + dy, p.longitude + dx));
        }
      }
    }
    return keys;
  }

  /// Every cell within about [metres] of [centre].
  static Set<String> around(LatLng centre, double metres) {
    final dLat = metres / 111195;
    final dLon = metres / (111195 * math.cos(centre.latitudeInRad));
    final keys = <String>{};
    for (var lat = centre.latitude - dLat; lat <= centre.latitude + dLat + _lat; lat += _lat) {
      for (var lon = centre.longitude - dLon; lon <= centre.longitude + dLon + _lon; lon += _lon) {
        final k = keyOf(math.min(lat, centre.latitude + dLat), math.min(lon, centre.longitude + dLon));
        keys.add(k);
      }
    }
    return keys;
  }

  /// Does a way touch a cell with its bounding box?
  static bool touches(SpeedWay way, String key) {
    final (s, w, n, e) = bounds(key);
    var minLat = 90.0, maxLat = -90.0, minLon = 180.0, maxLon = -180.0;
    for (final p in way.points) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLon = math.min(minLon, p.longitude);
      maxLon = math.max(maxLon, p.longitude);
    }
    return maxLat >= s && minLat <= n && maxLon >= w && minLon <= e;
  }

  /// The ways that run close to [line] (within about 50 m), so the lookup
  /// does not have to search a whole cell's roads at every GPS fix.
  static List<SpeedWay> near(Iterable<SpeedWay> ways, List<LatLng> line) {
    final grid = <String>{};
    for (final p in _samples(line, 25)) {
      final y = (p.latitude / 0.0005).floor(), x = (p.longitude / 0.0008).floor();
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          grid.add('${y + dy}_${x + dx}');
        }
      }
    }
    bool hit(LatLng p) =>
        grid.contains('${(p.latitude / 0.0005).floor()}_${(p.longitude / 0.0008).floor()}');
    return [
      for (final way in ways)
        if (_samples(way.points, 25).any(hit)) way,
    ];
  }

  /// The line with extra points so that no gap is longer than [metres].
  static Iterable<LatLng> _samples(List<LatLng> line, double metres) sync* {
    if (line.isEmpty) return;
    yield line.first;
    for (var i = 1; i < line.length; i++) {
      final a = line[i - 1], b = line[i];
      final dy = (b.latitude - a.latitude) * 111195;
      final dx = (b.longitude - a.longitude) * 111195 * math.cos(a.latitudeInRad);
      final parts = (math.sqrt(dy * dy + dx * dx) / metres).ceil();
      for (var k = 1; k <= parts; k++) {
        final t = k / parts;
        yield LatLng(a.latitude + t * (b.latitude - a.latitude),
            a.longitude + t * (b.longitude - a.longitude));
      }
    }
  }
}
