import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/destination_planner.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/return_route.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/memory_dir.dart';

/// Free drive (part A) and the offline route (part B) working together.

const _metre = 1 / 111195.0;
LatLng _at(double m, {double east = 0}) => LatLng(50 + m * _metre, 10.0 + east * _metre * 1.55);
final _goal = Place(name: 'Ziel', subtitle: '', location: _at(4000));
final _home = Place(name: 'Zuhause', subtitle: '', location: _at(80));

Map<String, dynamic> _way(int id, double lon, String speed) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': 'primary', 'maxspeed': speed},
  'geometry': [
    for (var i = 0; i <= 40; i++) {'lat': 50.0 + 0.04 * i / 40, 'lon': lon},
  ],
};

Map<String, dynamic> _straight(LatLng from, LatLng to) {
  Map<String, Object> step(String type, LatLng at, double d) => {
    'distance': d,
    'duration': d / 14,
    'name': 'Weg',
    'maneuver': {
      'type': type,
      'location': [at.longitude, at.latitude],
    },
  };
  final len = (to.latitude - from.latitude).abs() / _metre;
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': len,
        'duration': len / 14,
        'geometry': {
          'coordinates': [
            [from.longitude, from.latitude],
            [to.longitude, to.latitude],
          ],
        },
        'legs': [
          {
            'steps': [step('depart', from, len), step('arrive', to, 0)],
          },
        ],
      },
    ],
  };
}

LatLng _coord(String s) {
  final p = s.split(',');
  return LatLng(double.parse(p[1]), double.parse(p[0]));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late MemoryDir dir;
  late DateTime now;
  late bool online;
  late List<Uri> asked;
  late int roadRequests;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = MemoryDir();
    ReturnRoutes.overrideDir = dir;
    DestinationPlanner.retryDelay = (s) => Duration(milliseconds: s * 4);
    online = true;
    asked = [];
    roadRequests = 0;
    now = DateTime(2026, 12, 22, 10);
    final client = MockClient((r) async {
      if (r.url.host.contains('photon') || r.url.host.contains('nominatim')) {
        return jsonResponse({'features': []});
      }
      asked.add(r.url);
      if (!online) throw Exception('no network');
      final coords = r.url.pathSegments.last.split(';');
      return jsonResponse(_straight(_coord(coords.first), _coord(coords.last)));
    });
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: client),
      router: RoutingService(client: client),
      storage: StorageService(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(
        client: MockClient((_) async {
          roadRequests++;
          return jsonResponse({
            'elements': [_way(1, 10.0, '70'), _way(2, 10.01, '30')],
          });
        }),
        wait: (_) async {},
      ),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() {
    c.dispose();
    ReturnRoutes.overrideDir = null;
    DestinationPlanner.retryDelay = (s) => Duration(seconds: s);
  });

  Future<void> idle([int ms = 40]) => Future<void>.delayed(Duration(milliseconds: ms));

  Future<void> drive(double m, int seconds, {double east = 0, double heading = 0}) async {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(
        _at(m + i * 14, east: east),
        speed: 14,
        accuracy: 5,
        heading: heading,
        time: now,
      );
    }
    await idle();
  }

  Future<void> navigate() async {
    c.applyPosition(_at(0), speed: 14, accuracy: 5, heading: 0, time: now);
    await c.selectPlace(_goal);
    c.startNavigation();
    await idle();
  }

  test('beside the route both run: the roads around the car and the new route', () async {
    await navigate();
    await drive(100, 6);
    asked.clear();
    final before = roadRequests;
    // turn off to the east onto the road with limit 30, over three fixes and more
    for (var i = 1; i <= 8; i++) {
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(
        LatLng(_at(600).latitude + i * 1e-5, 10.0 + 0.0008 * i),
        speed: 10,
        accuracy: 5,
        heading: 90,
        time: now,
      );
    }
    await idle(80);
    for (var i = 0; i < 10; i++) {
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(LatLng(_at(620).latitude + i * 1e-4, 10.01), speed: 10, accuracy: 5, heading: 0, time: now);
    }
    await idle(80);
    expect(
      asked.where((u) => u.queryParameters.containsKey('bearings')),
      isNotEmpty,
      reason: 'the new route is asked for',
    );
    expect(roadRequests, greaterThan(before), reason: 'the roads beside the route are loaded');
    expect(c.nav?.offRoute, isFalse, reason: 'the new route is taken');
  });

  test('a new destination without network during a free drive: it stays, the drive goes on', () async {
    await drive(100, 14);
    expect(c.free.active, isTrue);
    online = false;
    await c.selectPlace(_goal);
    expect(c.waitingForNet, isTrue);
    expect(c.free.active, isTrue, reason: 'the drive is not stopped by a destination without route');
    c.limits.tapSign(60);
    await drive(400, 4);
    expect(c.limits.shownLimit, 60);
    online = true;
    await idle(400);
    expect(c.waitingForNet, isFalse);
    expect(c.routes, hasLength(1));
  });

  test('navigation without network ended: free drive goes on, the way home is the saved one', () async {
    await navigate();
    await drive(100, 6);
    expect(dir.files, contains('return_route.json'));
    online = false;
    c.stopNavigation();
    await drive(3900, 14);
    expect(c.free.active, isTrue, reason: 'the free drive starts again after the navigation');
    c.applyPosition(_at(3950), speed: 14, accuracy: 5, heading: 180, time: now);
    await c.selectPlace(_home);
    expect(c.waitingForNet, isTrue);
    expect(c.route!.stored, isTrue);
    expect(c.free.active, isTrue);
  });

  test('a replacement route keeps an own limit instead of deleting it', () async {
    await navigate();
    await drive(100, 6);
    c.stopNavigation();
    online = false;
    c.applyPosition(_at(3950), speed: 14, accuracy: 5, heading: 180, time: now);
    await c.selectPlace(_home);
    expect(c.route!.stored, isTrue);
    c.startNavigation();
    await idle();
    c.applyPosition(_at(3900), speed: 14, accuracy: 5, heading: 180, time: now);
    c.limits.tapSign(60);
    expect(c.limits.own.sign, 60);
    online = true;
    await idle(400); // the fresh route replaces the saved one
    expect(c.route!.stored, isFalse);
    expect(c.limits.own.sign, 60);
    expect(c.limits.shownLimit, 60);
  });
}
