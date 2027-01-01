import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

LatLng _p(double n, double e) => LatLng(50 + n / 111195, 10 + e / (111195 * 0.6428));

Map<String, Object> _way(int id, List<LatLng> pts) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': 'residential', 'name': 'Weg $id', 'maxspeed': '50'},
  'geometry': [
    for (final q in pts) {'lat': q.latitude, 'lon': q.longitude},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Drives north and turns right into the light blue road at 400 m.
  Future<void> turnOff({
    bool closed = false,
    required void Function(NaviController c, RouteResult before, int asked) check,
  }) async {
    SharedPreferences.setMockInitialValues({});
    var asked = 0;
    final router = MockClient((_) async {
      asked++;
      return jsonResponse(osrmNorth());
    });
    final c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: router),
      router: RoutingService(client: router),
      storage: StorageService(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'elements': [
                _way(1, [for (var n = -200.0; n <= 2400; n += 100) _p(n, 0)]),
                // Known only between junctions of the route.
                _way(3, [_p(200, 0), _p(200, -100)]),
                _way(4, [_p(1500, 0), _p(1500, -100)]),
                _way(2, [_p(400, 0), _p(400, 200), _p(900, 200), _p(900, 0)]),
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
        wait: (_) async {},
      ),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
    addTearDown(c.dispose);
    Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 40));
    c.applyPosition(_p(0, 0));
    await c.selectPlace(Place(name: 'Ziel', subtitle: '', location: _p(2001, 0)));
    c.startNavigation();
    await idle();
    var time = DateTime(2026);
    void fix(double n, double e, double heading) {
      time = time.add(const Duration(seconds: 1));
      c.applyPosition(_p(n, e), speed: 10, accuracy: 5, heading: heading, time: time);
    }

    for (var n = 10.0; n <= 390; n += 10) {
      fix(n, 0, 0);
      if (n % 100 == 0) await idle();
    }
    for (var i = 0; i < 50 && c.sideRoads.ahead(c.along).isEmpty; i++) {
      await idle();
    }
    final first = c.sideRoads.ahead(c.along).first;
    expect(distanceMeters(first.first, _p(400, 0)), lessThan(2));
    if (closed) c.reporter.reports.add(ReportKind.closure, _p(700, 200));
    final before = c.engine!.route;
    asked = 0;
    fix(400, 6, 90);
    fix(400, 16, 90);
    fix(400, 26, 90);
    fix(400, 36, 90);
    check(c, before, asked);
  }

  test('turning into a light blue road the navigation goes on along it at once, without asking', () async {
    await turnOff(
      check: (c, before, asked) {
        final now = c.engine!.route;
        expect(now, isNot(same(before)));
        expect(asked, 0);
        expect(c.nav!.offRoute, isFalse);
        expect(c.routing, isFalse);
        expect(now.points.last, before.points.last);
        // 200 m aside and back again, the rest as before.
        expect(now.lineLength, closeTo(before.lineLength - 400 + 400, 15));
        expect(c.route, same(now), reason: 'the map draws it');
      },
    );
  });

  test('not if a closure was reported on it: then a new route is asked for as before', () async {
    await turnOff(
      closed: true,
      check: (c, before, asked) {
        expect(c.engine!.route, same(before));
        expect(c.nav!.offRoute, isTrue);
      },
    );
  });
}
