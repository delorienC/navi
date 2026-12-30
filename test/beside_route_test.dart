import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';

LatLng _at(double east, double north) => LatLng(50 + north / 111195, 10 + east / (111195 * 0.6428));

void main() {
  final line = [for (var n = 0.0; n <= 2000; n += 100) _at(0, n)];
  final cumulative = cumulativeDistances(line);
  final route = RouteResult(
    points: line,
    cumulative: cumulative,
    distance: 2000,
    duration: 200,
    mode: TravelMode.car,
    steps: const [],
  );

  test('crawling away from the route the arrow does not swing between road and course', () {
    final engine = NavigationEngine(route);
    engine.update(_at(0, 500), accuracy: 5, speed: 8, heading: 0);
    // To the east at 10 to 12 km/h: around the speed from which a course counts.
    final seen = [
      for (final (i, speed) in [3.3, 2.8, 3.2, 2.7, 3.4, 2.9].indexed)
        engine.update(_at(12.0 + i, 510), accuracy: 5, speed: speed, heading: 90).beside,
    ];
    expect(seen, everyElement(isTrue));
    // Standing there says nothing new, driving along the road again does.
    expect(engine.update(_at(14, 510), accuracy: 5, speed: 0).beside, isTrue);
    expect(engine.update(_at(10, 525), accuracy: 5, speed: 5, heading: 10).beside, isFalse);
  });

  test('on the road one wrong course changes nothing', () {
    final engine = NavigationEngine(route);
    for (var n = 0.0; n < 400; n += 10) {
      final wrong = n == 200;
      expect(engine.update(_at(2, n), accuracy: 5, speed: 10, heading: wrong ? 90 : 0).beside, isFalse);
    }
  });
}
