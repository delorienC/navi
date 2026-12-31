import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const double _earthRadius = 6371008.8;

double _rad(double d) => d * math.pi / 180.0;

/// The distance of two points in metres (haversine).
double distanceMeters(LatLng a, LatLng b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.latitude)) * math.cos(_rad(b.latitude)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadius * math.asin(math.min(1.0, math.sqrt(h)));
}

/// The bearing from a to b in degrees (0 = north, clockwise).
double bearingDegrees(LatLng a, LatLng b) {
  final lat1 = _rad(a.latitude), lat2 = _rad(b.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final y = math.sin(dLon) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

/// Largest difference between driving direction and road direction that still
/// counts as driving along the road.
const double _maxHeadingGap = 100;

/// Smallest angle between two bearings, 0 to 180 degrees.
double angleBetween(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// The distance from the start to each point of a line.
List<double> cumulativeDistances(List<LatLng> pts) {
  final out = List<double>.filled(pts.length, 0);
  for (var i = 1; i < pts.length; i++) {
    out[i] = out[i - 1] + distanceMeters(pts[i - 1], pts[i]);
  }
  return out;
}

/// A point projected onto a line.
class LineProjection {
  /// Index of the segment (point i to i+1).
  final int segment;

  /// How far the point lies from the line, in metres.
  final double offset;

  /// The way from the start of the line to [point], in metres.
  final double along;

  /// The nearest point on the line.
  final LatLng point;

  const LineProjection(this.segment, this.offset, this.along, this.point);
}

/// Projects [p] onto the line [pts]. [fromSegment] and [toSegment] limit the
/// search to a part of it (no jumps where the line crosses itself).
/// With [heading], only segments pointing within [maxHeadingGap] degrees of
/// that way are considered; the returned offset is infinite if there is none.
LineProjection projectOnLine(
  LatLng p,
  List<LatLng> pts,
  List<double> cumulative, {
  int fromSegment = 0,
  int? toSegment,
  double? heading,
  double maxHeadingGap = _maxHeadingGap,
}) {
  if (pts.length < 2) {
    final d = pts.isEmpty ? double.infinity : distanceMeters(p, pts.first);
    return LineProjection(0, d, 0, pts.isEmpty ? p : pts.first);
  }
  final last = math.min(toSegment ?? pts.length - 2, pts.length - 2);
  final start = math.max(0, math.min(fromSegment, last));
  final cosLat = math.cos(_rad(p.latitude));
  // A flat projection (metres) around p: good enough for short segments.
  double mx(LatLng q) => _rad(q.longitude - p.longitude) * _earthRadius * cosLat;
  double my(LatLng q) => _rad(q.latitude - p.latitude) * _earthRadius;

  var best = LineProjection(start, double.infinity, 0, pts[start]);
  for (var i = start; i <= last; i++) {
    final ax = mx(pts[i]), ay = my(pts[i]);
    final bx = mx(pts[i + 1]), by = my(pts[i + 1]);
    final dx = bx - ax, dy = by - ay;
    if (heading != null && angleBetween(heading, math.atan2(dx, dy) * 180 / math.pi) > maxHeadingGap) {
      continue;
    }
    final len2 = dx * dx + dy * dy;
    var t = len2 == 0 ? 0.0 : -(ax * dx + ay * dy) / len2;
    t = t.clamp(0.0, 1.0);
    final px = ax + t * dx, py = ay + t * dy;
    final off = math.sqrt(px * px + py * py);
    if (off < best.offset) {
      final segLen = cumulative[i + 1] - cumulative[i];
      final foot = LatLng(
        pts[i].latitude + t * (pts[i + 1].latitude - pts[i].latitude),
        pts[i].longitude + t * (pts[i + 1].longitude - pts[i].longitude),
      );
      best = LineProjection(i, off, cumulative[i] + t * segLen, foot);
    }
  }
  return best;
}

/// What is left of the line after [meters].
List<LatLng> restOfLine(List<LatLng> pts, List<double> cumulative, double meters) => meters <= 0
    ? pts
    : [
        pointAlong(pts, cumulative, meters),
        for (var i = 0; i < pts.length; i++)
          if (cumulative[i] > meters) pts[i],
      ];

/// The point [meters] along the line.
LatLng pointAlong(List<LatLng> pts, List<double> cumulative, double meters) {
  if (pts.isEmpty) throw ArgumentError('leere Linie');
  if (meters <= 0) return pts.first;
  for (var i = 1; i < pts.length; i++) {
    if (cumulative[i] >= meters) {
      final seg = cumulative[i] - cumulative[i - 1];
      final t = seg == 0 ? 0.0 : (meters - cumulative[i - 1]) / seg;
      return LatLng(
        pts[i - 1].latitude + t * (pts[i].latitude - pts[i - 1].latitude),
        pts[i - 1].longitude + t * (pts[i].longitude - pts[i - 1].longitude),
      );
    }
  }
  return pts.last;
}
