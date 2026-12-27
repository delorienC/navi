import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/motorbike_bans.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/wish_phone.dart';

/// A file as tool/build_motorbike.py writes it.
Uint8List bansFile(List<({bool weekend, List<LatLng> line})> roads) {
  final d = BytesBuilder()..add('NAVIBIK1'.codeUnits);
  void number(int n, int bytes) => d.add([for (var i = 0; i < bytes; i++) n >> (8 * i) & 255]);
  int e5(double v) => (v * 1e5).round();
  number(roads.length, 4);
  for (final r in roads) {
    number(r.weekend ? 1 : 0, 1);
    number(r.line.length, 2);
    number(e5(r.line.first.latitude), 4);
    number(e5(r.line.first.longitude), 4);
    for (var i = 1; i < r.line.length; i++) {
      number(e5(r.line[i].latitude) - e5(r.line[i - 1].latitude), 2);
      number(e5(r.line[i].longitude) - e5(r.line[i - 1].longitude), 2);
    }
  }
  return d.toBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late WishPhone phone;
  late NaviController c;
  late List<String> asked;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    asked = [];
    tmp = Directory.systemTemp.createTempSync('navi_modes');
    writePack('${tmp.path}/a.pack', const [
      TestWay(1, [(0, 0), (3000, 0)], tags: {'highway': 'primary'}),
      TestWay(2, [(0, 0), (0, 600), (3000, 600), (3000, 0)], tags: {'highway': 'secondary'}),
    ]);
    phone = WishPhone('${tmp.path}/a.pack');
    // The server always answers with the straight road.
    final server = MockClient((q) async {
      if (!q.url.path.contains('/route/')) return http.Response('', 404);
      asked.add(q.url.pathSegments.first);
      List<double> p(LatLng l) => [l.longitude, l.latitude];
      Map<String, Object> step(String type, LatLng l, double m) => {
        'distance': m,
        'duration': m / 15,
        'name': 'Hauptstraße',
        'maneuver': {'type': type, 'location': p(l)},
      };
      return http.Response(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 3000,
              'duration': 200,
              'geometry': {
                'coordinates': [p(at(0, 0)), p(at(3000, 0))],
              },
              'legs': [
                {
                  'steps': [step('depart', at(0, 0), 3000), step('arrive', at(3000, 0), 0)],
                },
              ],
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: server),
      router: RoutingService(client: server, localRouter: phone),
      storage: StorageService(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: server),
      traffic: TrafficService(client: server),
    );
  });
  tearDown(() {
    MotorbikeBans.override = null;
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  test('another destination ends the calculation that still runs', () async {
    phone.endless = true;
    Place place(num n) => Place(name: '$n', subtitle: '', location: at(n, 0));
    c.applyPosition(at(0, 0));
    await c.selectPlace(place(3000));
    await pumpEventQueue();
    expect(phone.running, 1);
    await c.selectPlace(place(2000));
    await pumpEventQueue();
    expect(phone.running, 1, reason: 'only the new one');
    c.closeDestination();
    await pumpEventQueue();
    expect(phone.running, 0);
  });

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));
  Future<void> choose() async {
    c.applyPosition(at(0, 0));
    await c.selectPlace(Place(name: 'Ziel', subtitle: '', location: at(3000, 0)));
    await settle();
  }

  test('back to the car: the routes are still there, nothing is calculated anew', () async {
    await choose();
    final car = c.routes;
    expect(car, isNotEmpty);
    c.selectRoute(car.length - 1);
    c.setMode(TravelMode.bike);
    await settle();
    c.setMode(TravelMode.foot);
    await settle();
    expect(asked, ['routed-car', 'routed-bike', 'routed-foot']);
    final wishes = phone.asked.length;
    c.setMode(TravelMode.car);
    expect(c.routing, isFalse);
    expect(c.routes, same(car));
    expect(c.selected, car.length - 1, reason: 'also the choice');
    c.setMode(TravelMode.bike);
    expect(c.route!.mode, TravelMode.bike);
    await settle();
    expect(asked, hasLength(3));
    expect(phone.asked, hasLength(wishes));
  });

  test('looking at the bicycle does not stop the search for the car', () async {
    c.applyPosition(at(0, 0));
    await c.selectPlace(Place(name: 'Ziel', subtitle: '', location: at(3000, 0)));
    c.setMode(TravelMode.bike);
    await settle();
    expect(c.route!.mode, TravelMode.bike);
    c.setMode(TravelMode.car);
    expect(c.plan.optionsPending, isFalse);
    expect({for (final r in c.routes) ...r.wishes}, containsAll(RouteWish.plain));
    expect(phone.asked.where((w) => w.length > 1), hasLength(1));
  });

  test('from another place, or for another goal, it is calculated anew', () async {
    await choose();
    c.setMode(TravelMode.bike);
    await settle();
    c.applyPosition(at(500, 0));
    c.setMode(TravelMode.car);
    await settle();
    expect(asked.where((a) => a == 'routed-car'), hasLength(2));
    c.setMode(TravelMode.bike);
    await c.selectPlace(Place(name: 'Anders', subtitle: '', location: at(2500, 0)));
    await settle();
    c.setMode(TravelMode.car);
    await settle();
    expect(asked.where((a) => a == 'routed-car'), hasLength(3));
  });

  group('motorbike', () {
    final main = [for (var n = 800; n <= 1600; n += 200) at(n, 0)];
    bool straight(RouteResult r) => projectOnLine(at(1200, 0), r.points, r.cumulative).offset < 20;

    test('as by car, but round what is closed to motorbikes', () async {
      MotorbikeBans.override = MotorbikeBans(bansFile([(weekend: false, line: main)]));
      await choose();
      expect(straight(c.route!), isTrue, reason: 'a car may');
      c.setMode(TravelMode.motorbike);
      await settle();
      expect(asked, ['routed-car', 'routed-car']);
      expect(c.routes, isNotEmpty);
      expect(c.routes.any(straight), isFalse);
      c.startNavigation();
      expect(c.engine!.route.mode.motor, isTrue);
      expect(await StorageService().travelMode(), TravelMode.motorbike);
    });

    test('without a closed road the way of the server', () async {
      MotorbikeBans.override = MotorbikeBans(
        bansFile([
          (weekend: false, line: [at(1200, -100), at(1200, 100)]),
        ]),
      );
      c.plan.mode = TravelMode.motorbike;
      await choose();
      expect(straight(c.routes.first), isTrue, reason: 'it only crosses the closed road');
    });

    test('closed on weekends only', () {
      final bans = MotorbikeBans(bansFile([(weekend: true, line: main)]));
      expect(bans.around(at(0, 0), at(3000, 0), DateTime(2026, 12, 25)), isEmpty, reason: 'a Friday');
      expect(bans.around(at(0, 0), at(3000, 0), DateTime(2026, 12, 26)), hasLength(2));
      expect(bans.around(LatLng(53, 10), LatLng(53.1, 10), DateTime(2026, 12, 26)), isEmpty);
    });
  });
}
