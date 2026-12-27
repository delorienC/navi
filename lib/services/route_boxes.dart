import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';

/// The same answers as [projectOnLine] on the whole route, much sooner: parts
/// of the route that lie farther off than what is found are not looked at.
class RouteBoxes {
  final RouteResult route;
  final Float64List _box; // south, north, west, east of every part
  static const _size = 64;

  RouteBoxes(this.route) : _box = Float64List(((route.points.length - 2) ~/ _size + 1) * 4) {
    final pts = route.points;
    for (var part = 0; part * 4 < _box.length; part++) {
      var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
      for (var i = part * _size; i <= math.min((part + 1) * _size, pts.length - 1); i++) {
        south = math.min(south, pts[i].latitude);
        north = math.max(north, pts[i].latitude);
        west = math.min(west, pts[i].longitude);
        east = math.max(east, pts[i].longitude);
      }
      _box.setAll(part * 4, [south, north, west, east]);
    }
  }

  LineProjection project(LatLng p) {
    final wide = math.cos(p.latitude * math.pi / 180);
    double off(int part) {
      final i = part * 4;
      final y = math.max(0.0, math.max(_box[i] - p.latitude, p.latitude - _box[i + 1]));
      final x = math.max(0.0, math.max(_box[i + 2] - p.longitude, p.longitude - _box[i + 3])) * wide;
      return math.sqrt(y * y + x * x) * 111194.9;
    }

    LineProjection on(int part) =>
        projectOnLine(p, route.points, route.cumulative, fromSegment: part * _size, toSegment: (part + 1) * _size - 1);
    final many = _box.length ~/ 4;
    var nearest = 0, least = double.infinity;
    for (var part = 0; part < many; part++) {
      final d = off(part);
      if (d < least) {
        least = d;
        nearest = part;
      }
    }
    var best = on(nearest);
    for (var part = 0; part < many; part++) {
      if (part == nearest || off(part) > best.offset + 1) continue;
      final hit = on(part);
      if (hit.offset < best.offset || (hit.offset == best.offset && hit.along < best.along)) best = hit;
    }
    return best;
  }
}
