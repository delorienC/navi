import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/yard_start.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_guidance.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _p(double north, [double east = 0]) => LatLng(50 + north * _metre, 10 + east * _metre / 0.6428);

Map<String, Object> _way(int id, String kind, List<LatLng> line) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': kind},
  'geometry': [
    for (final p in line) {'lat': p.latitude, 'lon': p.longitude},
  ],
};

const _waiting = NavState(
  nextStep: null,
  stepAfter: null,
  distanceToNext: 0,
  remainingDistance: 2000,
  remainingDuration: 100,
  snappedPosition: LatLng(50, 10),
  routeBearing: 0,
  offRoute: false,
  arrived: false,
  waiting: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the wait for the street', () {
    late YardStart yard;
    setUp(() => yard = YardStart()..begin());
    YardStep feed(double north, double kmh, {bool? street = false, double? heading = 0}) =>
        yard.feed(_p(north), kmh / 3.6, heading, (_) => street);

    test('begins off the street and not on it', () {
      expect(feed(0, 0), YardStep.begins);
      yard.begin();
      expect(feed(0, 0, street: true), YardStep.none);
      expect(feed(5, 0), YardStep.none, reason: 'decided once');
      expect(yard.waiting, isFalse);
    });

    test('is judged as soon as the roads are known, but only near the start', () {
      expect(feed(0, 0, street: null), YardStep.none);
      expect(feed(1, 0), YardStep.begins);
      yard.begin();
      feed(0, 0, street: null);
      expect(feed(40, 5), YardStep.none);
      yard.begin();
      expect(feed(0, 50), YardStep.none, reason: 'the navigation was started while driving');
    });

    test('goes on up and down the ramps', () {
      feed(0, 0);
      for (final (m, kmh) in const [(20, 9), (60, 17), (110, 13), (80, 12), (20, 20), (80, 18), (50, 0), (20, 11)]) {
        expect(feed(m.toDouble(), kmh.toDouble()), YardStep.none);
      }
      expect(feed(40, 33), YardStep.ends, reason: 'that fast is a street');
      expect(feed(50, 33), YardStep.none, reason: 'only once');
    });

    test('ends far from the start and after some fixes on a street', () {
      feed(0, 0);
      expect(feed(151, 10), YardStep.ends);
      yard.begin();
      feed(0, 0);
      feed(10, 15, street: true);
      feed(14, 15); // a street beside the car park, matched by chance
      feed(18, 15, street: true);
      feed(22, 15, street: true);
      expect(feed(26, 15, street: true), YardStep.ends);
    });
  });

  group('a navigation from a car park', () {
    late TestVoice voice;
    late NaviController c;
    late int asked;
    late String firstRoad;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      voice = TestVoice();
      asked = 0;
      firstRoad = 'service';
    });
    tearDown(() => c.dispose());

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

    Future<void> start({bool simulate = false}) async {
      final client = MockClient((r) async {
        if (r.url.path.contains('/route/')) asked++;
        return jsonResponse(osrmNorth());
      });
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        router: RoutingService(client: client),
        storage: StorageService(),
        voice: voice,
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(
          client: MockClient(
            (_) async => jsonResponse({
              'elements': [
                _way(1, firstRoad, [_p(-50), _p(300)]),
                _way(2, 'residential', [_p(300), _p(2100)]),
              ],
            }),
          ),
          wait: (_) async {},
        ),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );
      c.applyPosition(_p(0));
      await c.selectPlace(Place(name: 'Ziel', subtitle: 'Stadt', location: _p(2000)));
      await settle();
      c.startNavigation(simulate: simulate);
      await settle();
      c.applyPosition(_p(0));
      asked = 0;
    }

    void drive(double north, double east, double kmh, double heading) =>
        c.applyPosition(_p(north, east), speed: kmh / 3.6, accuracy: 3, heading: heading);

    test('says so once, holds the map, asks for no route and follows no turn', () async {
      await start();
      expect(c.nav!.waiting, isTrue);
      expect(voice.said.where((t) => t == GuidanceTexts.firstToStreetSpoken), hasLength(1));
      voice.said.clear();
      final held = c.heading;
      for (var i = 0; i < 12; i++) {
        drive(20, 90, 15, i.isEven ? 90 : 270); // far beside the route
      }
      await settle();
      expect(c.nav!.waiting, isTrue);
      expect(c.nav!.offRoute, isFalse);
      expect(c.along, 0);
      expect(c.heading, held);
      expect(asked, 0);
      expect(voice.said, isEmpty);
    });

    test('off the route on the street it asks for a new one, once', () async {
      await start();
      drive(20, 90, 15, 90);
      drive(20, 130, 33, 90);
      expect(c.nav!.waiting, isFalse);
      expect(c.heading, 90);
      await settle();
      expect(asked, 1);
    });

    test('on the route on the street the guidance goes on without a new one', () async {
      await start();
      drive(40, 0, 33, 0);
      await settle();
      expect(asked, 0);
      expect(c.nav!.waiting, isFalse);
      expect(c.along, closeTo(40, 5));
    });

    test('from the edge of a street the guidance begins at once', () async {
      firstRoad = 'residential';
      await start();
      expect(c.nav!.waiting, isFalse);
      expect(voice.said, isNot(contains(GuidanceTexts.firstToStreetSpoken)));
    });

    test('a drive that is only tried does not wait', () async {
      await start(simulate: true);
      expect(c.nav!.waiting, isFalse);
      c.stopNavigation();
    });
  });

  testWidgets('the banner fits upright and across, also with large letters', (tester) async {
    for (final (width, height, scale) in const [(300.0, null, 1.0), (300.0, null, 2.5), (220.0, 84.0, 2.5)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Center(
              child: SizedBox(
                width: width,
                child: ManeuverBanner(
                  nav: _waiting,
                  mode: TravelMode.car,
                  rerouting: false,
                  gpsLost: false,
                  destinationName: 'Ziel',
                  maxHeight: height,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(GuidanceTexts.firstToStreet), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
