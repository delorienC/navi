import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/reroute_gate.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/traffic_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

RouteResult _route({TravelMode mode = TravelMode.car}) =>
    RoutingService.parseOsrm(osrmNorth(ref: 'A 8'), mode).first;

Object _closure(String id, double lat) => {
      'closure': [
        {
          'identifier': id,
          'isBlocked': 'true',
          'future': false,
          'title': 'A8 | Test',
          'subtitle': ' Nord -> Süd',
          'startTimestamp': '2026-12-21T06:54:00+01:00',
          'coordinate': {'lat': lat, 'long': 10.0},
          'description': ['Vollsperrung'],
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [10.0, lat - 0.001],
              [10.0, lat],
              [10.0, lat + 0.001],
            ]
          },
        }
      ]
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('RerouteGate', () {
    final t0 = DateTime(2026, 12, 21, 9);

    test('waits 8, 16, 32, 32 seconds after each failure', () {
      final gate = RerouteGate();
      var now = t0;
      final waits = <int>[];
      for (var i = 0; i < 4; i++) {
        gate.begin(now);
        gate.fail();
        var seconds = 0;
        while (!gate.allowed(now.add(Duration(seconds: seconds)))) {
          seconds++;
        }
        waits.add(seconds);
        now = now.add(Duration(seconds: seconds));
      }
      expect(waits, [8, 16, 32, 32]);
    });

    test('the notice comes once until the gate is reset', () {
      final gate = RerouteGate();
      expect(gate.takeAnnouncement(), isTrue);
      expect(gate.takeAnnouncement(), isFalse);
      gate.reset();
      expect(gate.takeAnnouncement(), isTrue);
    });
  });

  group('limit', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('switches on 3 km/h above and off only 1 km/h above', () {
      expect(isOverLimit(kmh: 53, limit: 50, wasOver: false), isFalse);
      expect(isOverLimit(kmh: 54, limit: 50, wasOver: false), isTrue);
      expect(isOverLimit(kmh: 52, limit: 50, wasOver: true), isTrue);
      expect(isOverLimit(kmh: 51, limit: 50, wasOver: true), isFalse);
    });

    test('nothing is shown on foot or by bike, nor before a limit is known', () {
      final watch = SpeedWatch(OverpassService(
          client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}));
      watch.start(_route(mode: TravelMode.foot));
      watch.update(const LatLng(50.001, 10.0), 0, 10);
      expect(watch.shownLimit, isNull);
      expect(watch.over, isFalse);
      watch.start(_route());
      watch.update(const LatLng(50.001, 10.0), 0, 10);
      expect(watch.shownLimit, isNull);
      watch.stop();
    });
  });

  group('TrafficWatch', () {
    late int changes;
    late TrafficWatch watch;

    setUp(() {
      changes = 0;
      watch = TrafficWatch(
        TrafficService(
          client: MockClient((request) async => request.url.path.endsWith('/closure')
              ? jsonResponse(_closure('C1', 50.009))
              : http.Response('{"warning":[],"roadworks":[]}', 200)),
        ),
        () => changes++,
      );
    });

    test('shows closures on the route that are still ahead', () async {
      await watch.load(_route());
      expect(changes, 1);
      expect(watch.ahead(0), hasLength(1));
      expect(watch.ahead(0).single.blocksRoute, isTrue);
      expect(watch.ahead(5000), isEmpty);
    });

    test('a dismissed report is left out, but each closure is announced once', () async {
      await watch.load(_route());
      expect(watch.takeNewClosures(0), hasLength(1));
      expect(watch.takeNewClosures(0), isEmpty);
      watch.dismiss('C1');
      expect(watch.ahead(0), isEmpty);
      expect(watch.ahead(0, withDismissed: true), hasLength(1));
    });

    test('clearing forgets everything', () async {
      await watch.load(_route());
      watch.clear();
      expect(watch.report.events, isEmpty);
      expect(watch.takeNewClosures(0), isEmpty);
    });
  });
}
