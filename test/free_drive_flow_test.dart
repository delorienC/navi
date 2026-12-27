import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10.0);

Map<String, dynamic> _way(int id, double a, double b, String maxspeed) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': 'primary', 'maxspeed': maxspeed},
  'geometry': [
    for (var i = 0; i <= 10; i++) {'lat': a + (b - a) * i / 10, 'lon': 10.0},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late StorageService storage;
  late DateTime now;
  var network = true;
  var requests = 0;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    network = true;
    requests = 0;
    now = DateTime(2026, 12, 22, 10);
    storage = StorageService();
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: storage,
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(
        client: MockClient((_) async {
          requests++;
          if (!network) throw Exception('no network');
          return jsonResponse({
            'elements': [_way(1, 50.0, 50.02, '70')],
          });
        }),
        wait: (_) async {},
      ),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// One fix per second at 50 km/h going north from [m].
  Future<void> driveFrom(double m, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(_at(m + i * 14), speed: 14, accuracy: 5, heading: 0, time: now);
      await Future<void>.delayed(Duration.zero);
    }
    await settle();
  }

  group('free drive without a destination', () {
    test('begins by itself after 10 seconds of driving, not before', () async {
      await driveFrom(100, 8);
      expect(c.free.active, isFalse);
      expect(c.limits.signsAvailable, isFalse);
      await driveFrom(300, 5);
      expect(c.free.active, isTrue);
      expect(c.limits.free, isTrue);
    });

    test('the map shows the limit of the road under the car', () async {
      await driveFrom(100, 14);
      await driveFrom(300, 3);
      expect(c.limits.shownLimit, 70);
    });

    test('the driver can set a limit and it stays on the map without network', () async {
      network = false;
      await driveFrom(100, 14);
      c.limits.tapSign(60);
      expect(c.limits.shownLimit, 60);
      expect(c.limits.marks.map((m) => m.kmh), [60]);
      await driveFrom(400, 5);
      expect(c.limits.shownLimit, 60);
    });

    test('no network: no crash, tries again later but not at every fix', () async {
      network = false;
      await driveFrom(100, 14);
      final after = requests;
      await driveFrom(300, 10);
      expect(requests, after, reason: 'the pause after a failure holds');
      network = true;
      now = now.add(const Duration(minutes: 3));
      await driveFrom(500, 2);
      await driveFrom(600, 3);
      expect(c.limits.shownLimit, 70);
    });

    test('a car that stands (no driving) does not wake it up or load roads', () async {
      for (var i = 0; i < 30; i++) {
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(_at(100), speed: 0, accuracy: 5, time: now);
      }
      await settle();
      expect(c.free.active, isFalse);
      expect(requests, 0);
    });

    test('on foot or by bike nothing starts', () async {
      c.plan.mode = TravelMode.foot;
      await driveFrom(100, 20);
      expect(c.free.active, isFalse);
    });

    test('the end button ends it at once', () async {
      await driveFrom(100, 14);
      c.free.end();
      expect(c.free.active, isFalse);
      expect(c.limits.signsAvailable, isFalse);
    });

    test('a navigation takes over', () async {
      await driveFrom(100, 14);
      c.applyPosition(_at(300), speed: 14, accuracy: 5, heading: 0, time: now);
      await c.selectPlace(const Place(name: 'Ziel', subtitle: '', location: LatLng(50.018, 10.0)));
      c.startNavigation();
      expect(c.free.active, isFalse);
      expect(c.limits.free, isFalse);
    });

    test('an own limit of an earlier drive is set again by place and direction', () async {
      await storage.addOwnTrail(
        OwnTrail(
          sign: 30,
          kmh: 30,
          roadClass: RoadClass.urban,
          from: _at(500),
          to: _at(900),
          startedAt: DateTime(2026, 12, 20),
          endedAt: DateTime(2026, 12, 20),
          path: [for (var m = 500.0; m <= 900; m += 50) _at(m)],
        ),
      );
      await driveFrom(100, 14); // 100 .. 282
      await driveFrom(282, 14); // .. 478
      expect(c.limits.own.active, isFalse);
      await driveFrom(478, 3);
      expect(c.limits.own.sign, 30);
      await driveFrom(900, 4); // past its end
      expect(c.limits.own.active, isFalse);
    });

    test('the other direction does not set it', () async {
      await storage.addOwnTrail(
        OwnTrail(
          sign: 30,
          kmh: 30,
          roadClass: RoadClass.urban,
          from: _at(500),
          to: _at(900),
          startedAt: DateTime(2026, 12, 20),
          endedAt: DateTime(2026, 12, 20),
          path: [for (var m = 500.0; m <= 900; m += 50) _at(m)],
        ),
      );
      await driveFrom(100, 14);
      for (var i = 0; i < 6; i++) {
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(_at(520 - i * 8), speed: 14, accuracy: 5, heading: 180, time: now);
      }
      expect(c.limits.own.active, isFalse);
    });

    OwnTrail trail({required LatLng from, int kmh = 30}) => OwnTrail(
      sign: kmh,
      kmh: kmh,
      roadClass: RoadClass.urban,
      from: from,
      to: _at(900),
      startedAt: DateTime(2026, 12, 20),
      endedAt: DateTime(2026, 12, 20),
      path: [from, _at(600), _at(700), _at(900)],
    );

    test('a remembered limit ahead on the same road is announced', () async {
      await storage.addOwnTrail(trail(from: _at(600)));
      await driveFrom(100, 31); // up to about 600 m: the car is 100 m before it
      expect(c.ahead.limitHint, isNotNull);
      expect(c.ahead.limitHint!.spot.kmh, 30);
      expect(c.ahead.limitHint!.spot.own, isTrue);
    });

    test('nothing for a limit on another road beside the car', () async {
      await storage.addOwnTrail(trail(from: LatLng(50 + 600 * _metre, 10.002)));
      await driveFrom(100, 31);
      expect(c.ahead.limitHint, isNull);
    });

    test('nothing for a limit the car drives away from', () async {
      await storage.addOwnTrail(trail(from: _at(100)));
      await driveFrom(400, 20);
      expect(c.ahead.limitHint, isNull);
    });

    test('the town border ahead is announced as 50', () async {
      await storage.setTownGates([TownGate(_at(600), 0)]);
      await driveFrom(100, 31);
      expect(c.ahead.limitHint?.spot.kmh, 50);
    });
  });
}
