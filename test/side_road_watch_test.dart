import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/side_road_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/road_class.dart';

import 'support/fakes.dart';

void main() {
  const m = 1 / 111195.0;
  LatLng p(double north, double east) => LatLng(50.0005 + north * m, 10.0005 + east * m / 0.6428);
  Map<String, Object> way(int id, List<LatLng> pts) => {
    'type': 'way',
    'id': id,
    'tags': {'highway': 'residential'},
    'geometry': [
      for (final q in pts) {'lat': q.latitude, 'lon': q.longitude},
    ],
  };

  test('the lines come from the saved roads without a request, go when passed and with the route', () async {
    final line = [for (var n = 0.0; n <= 1000; n += 100) p(n, 0)];
    var asked = 0, changes = 0;
    final service = OverpassService(
      client: MockClient((_) async {
        asked++;
        return jsonResponse({
          'elements': [
            way(1, line),
            way(2, [p(300, 0), p(300, 150), p(700, 150), p(700, 0)]),
            way(3, [p(500, 0), p(500, -150)]),
          ],
        });
      }),
      wait: (_) async {},
    );
    final watch = SideRoadWatch(service, () => changes++, files: () async => const []);
    final route = RouteResult(
      points: line,
      cumulative: cumulativeDistances(line),
      distance: 1000,
      duration: 100,
      steps: const [],
      mode: TravelMode.car,
    );
    Future<void> fix(double along, int ways) async {
      watch.feed(route, along, p(along, 0), road: RoadClass.urban, loadedWays: ways);
      while (watch.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    await fix(0, 0);
    expect(asked, 0);
    expect(watch.ahead(0), isEmpty); // nothing saved yet

    await service.waysAround(p(500, 0), radius: 1500); // what the speed limits load
    final before = asked;
    await fix(20, 3);
    expect(asked, before);
    expect(watch.ahead(20), hasLength(1));
    expect(distanceMeters(watch.ahead(20).single.first, p(300, 0)), lessThan(1));
    expect(watch.ahead(310), isEmpty);
    expect(changes, greaterThan(0));
    watch.clear();
    expect(watch.ahead(20), isEmpty);
  });
}
