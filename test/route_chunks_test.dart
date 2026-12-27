import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/route_chunks.dart';

import 'speed_fixtures.dart';

void main() {
  test('simplifying keeps ends and corners, drops straight points', () {
    final line = [
      for (var i = 0; i <= 10; i++) LatLng(50 + i * 0.001, 8),
      for (var i = 1; i <= 10; i++) LatLng(50.01, 8 + i * 0.001),
    ];
    final s = simplifyLine(line);
    expect(s, [line.first, const LatLng(50.01, 8), line.last]);
  });

  test('simplifying the real A 66 route stays within tolerance', () {
    final route = a66Route();
    final s = simplifyLine(route, tolerance: 15);
    expect(s.length, lessThan(route.length));
    final cum = cumulativeDistances(s);
    for (final p in route) {
      expect(projectOnLine(p, s, cum).offset, lessThanOrEqualTo(15.5));
    }
  });

  test('chunks overlap by one point and cover the whole line', () {
    final line = [for (var i = 0; i < 25; i++) LatLng(50, 8 + i * 0.01)];
    final chunks = chunkLine(line, maxPoints: 10);
    expect(chunks.length, 3);
    expect(chunks.first.first, line.first);
    expect(chunks.last.last, line.last);
    for (var i = 1; i < chunks.length; i++) {
      expect(chunks[i].first, chunks[i - 1].last);
    }
  });

  test('chunks are limited by length', () {
    final line = [for (var i = 0; i < 20; i++) LatLng(50, 8 + i * 0.1)]; // ~7 km each
    final chunks = chunkLine(line, maxMeters: 20000);
    expect(chunks.length, greaterThan(3));
    for (final c in chunks) {
      expect(cumulativeDistances(c).last, lessThanOrEqualTo(20000));
    }
  });

  test('one long straight step is cut up', () {
    final chunks = chunkLine([const LatLng(50, 8), const LatLng(50, 10)]); // ~143 km
    expect(chunks.length, greaterThanOrEqualTo(4));
    expect(chunks.first.first, const LatLng(50, 8));
    expect(chunks.last.last, const LatLng(50, 10));
  });

  test('short and empty lines', () {
    expect(chunkLine([]), isEmpty);
    expect(chunkLine([const LatLng(50, 8)]).length, 1);
    expect(chunkLine([const LatLng(50, 8), const LatLng(50, 8.1)]).length, 1);
    expect(simplifyLine([const LatLng(50, 8), const LatLng(50, 8.1)]).length, 2);
  });
}
