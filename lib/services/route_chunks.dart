import 'package:latlong2/latlong.dart';

import 'geo_math.dart';

/// Reduces a line to the points that matter (Douglas-Peucker). Points further
/// than [tolerance] meters from the simplified line are kept.
List<LatLng> simplifyLine(List<LatLng> pts, {double tolerance = 15}) {
  if (pts.length < 3) return List.of(pts);
  final cumulative = cumulativeDistances(pts);
  final keep = List<bool>.filled(pts.length, false);
  keep[0] = keep[pts.length - 1] = true;
  final stack = <(int, int)>[(0, pts.length - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    var worst = -1.0;
    var worstIndex = -1;
    final segment = [pts[a], pts[b]];
    final segCum = [0.0, cumulative[b] - cumulative[a]];
    for (var i = a + 1; i < b; i++) {
      final d = projectOnLine(pts[i], segment, segCum).offset;
      if (d > worst) {
        worst = d;
        worstIndex = i;
      }
    }
    if (worst > tolerance) {
      keep[worstIndex] = true;
      stack.add((a, worstIndex));
      stack.add((worstIndex, b));
    }
  }
  return [
    for (var i = 0; i < pts.length; i++)
      if (keep[i]) pts[i],
  ];
}

/// Splits a line into pieces of at most [maxPoints] points and [maxMeters]
/// length. Neighbouring pieces share one point so no stretch is left out.
/// A single long step (a straight motorway after simplifying) is cut up first.
List<List<LatLng>> chunkLine(List<LatLng> line, {int maxPoints = 80, double maxMeters = 40000}) {
  if (line.length < 2) return line.isEmpty ? [] : [List.of(line)];
  final pts = _cutLongSteps(line, maxMeters / 2);
  final chunks = <List<LatLng>>[];
  var current = <LatLng>[pts.first];
  var length = 0.0;
  for (var i = 1; i < pts.length; i++) {
    final step = distanceMeters(pts[i - 1], pts[i]);
    if (current.length >= maxPoints || (length + step > maxMeters && current.length > 1)) {
      chunks.add(current);
      current = [pts[i - 1]];
      length = 0;
    }
    current.add(pts[i]);
    length += step;
  }
  chunks.add(current);
  return chunks;
}

List<LatLng> _cutLongSteps(List<LatLng> pts, double maxStep) {
  final out = <LatLng>[pts.first];
  for (var i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    final parts = (distanceMeters(a, b) / maxStep).ceil();
    for (var k = 1; k < parts; k++) {
      final t = k / parts;
      out.add(LatLng(a.latitude + t * (b.latitude - a.latitude), a.longitude + t * (b.longitude - a.longitude)));
    }
    out.add(b);
  }
  return out;
}
