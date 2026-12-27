import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/route_grid.dart';

void main() {
  RouteResult route(List<LatLng> pts) => RouteResult(
    points: pts,
    cumulative: cumulativeDistances(pts),
    steps: const [],
    distance: 1,
    duration: 1,
    mode: TravelMode.car,
  );

  // A winding way with loops, long and short stretches.
  final random = math.Random(7);
  final pts = [const LatLng(50, 8)];
  var way = 0.0;
  for (var i = 0; i < 3000; i++) {
    way += (random.nextDouble() - 0.5) * 1.2;
    final far = i % 50 == 0 ? 0.03 : 0.0006;
    pts.add(LatLng(pts.last.latitude + far * math.cos(way), pts.last.longitude + far * 1.5 * math.sin(way)));
  }
  final r = route(pts);

  test('finds the same place on the route as the search over all of it', () {
    final grid = RouteGrid(r);
    var near = 0;
    for (var i = 0; i < 1500; i++) {
      final on = pts[random.nextInt(pts.length)];
      final p = LatLng(
        on.latitude + (random.nextDouble() - 0.5) * 0.004,
        on.longitude + (random.nextDouble() - 0.5) * 0.006,
      );
      final heading = i.isEven ? null : random.nextDouble() * 360;
      final all = projectOnLine(p, r.points, r.cumulative, heading: heading), hit = grid.project(p, heading: heading);
      if (all.offset > RouteGrid.reach) continue;
      near++;
      expect(hit!.offset, all.offset);
      expect(hit.along, closeTo(all.along, 0.01));
    }
    expect(near, greaterThan(800));
    expect(grid.project(const LatLng(20, 8)), isNull);
  });

  test('looks at a small part of the route only', () {
    final grid = RouteGrid(r);
    final clock = Stopwatch()..start();
    for (var i = 0; i < 300; i++) {
      projectOnLine(pts[i * 9], r.points, r.cumulative);
    }
    final all = clock.elapsedMicroseconds;
    clock.reset();
    for (var i = 0; i < 300; i++) {
      grid.project(pts[i * 9]);
    }
    expect(clock.elapsedMicroseconds * 4, lessThan(all));
  });
}
