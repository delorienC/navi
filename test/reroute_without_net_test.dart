import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/reroute_rules.dart';
import 'package:navi/logic/rerouter.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/wish_phone.dart';

RouteResult _line(List<LatLng> points) {
  final cum = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: cum.last,
    duration: cum.last / 10,
    mode: TravelMode.car,
    cumulative: cum,
  );
}

/// Turning off on purpose in a dead spot, as on the way down from a mountain.
void main() {
  late Directory tmp;
  late String file;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('navi_dead_spot');
    file = '${tmp.path}/a.pack';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  bool passes(RouteResult r, num n, num e) => projectOnLine(at(n, e), r.points, r.cumulative).offset < 5;

  // The goal lies north. The car left the road there and goes east; a drive to
  // turn round in lies just ahead, the way on is 6 km longer.
  const north = TestWay(1, [(0, 0), (3000, 0)], tags: {'highway': 'primary'});
  const east = TestWay(2, [(0, 0), (0, 900), (0, 1100), (0, 4000)], tags: {'highway': 'primary'});
  const drive = TestWay(3, [(0, 1100), (60, 1100)], tags: {'highway': 'service'});
  const on = TestWay(4, [(0, 4000), (3000, 4000), (3000, 0)], tags: {'highway': 'primary'});

  group('the phone does not turn the car round', () {
    RouteResult ask(RouteWish w, List<TestWay> ways, {double? heading = 90, List<LatLng> back = const []}) {
      writePack(file, ways);
      return OfflineRouter.calculateWishes([
        file,
      ], WishJob([at(0, 1050), at(3000, 0)], [w], heading: heading, back: back)).single;
    }

    test('it goes on, also if that is 6 km longer, for every wish', () {
      for (final w in RouteWish.plain) {
        final r = ask(w, const [north, east, drive, on]);
        expect(passes(r, 1500, 4000), isTrue, reason: '$w');
        expect(r.steps.where((s) => s.maneuver.modifier == 'uturn'), isEmpty, reason: '$w');
      }
    });

    test('in a dead end it does', () {
      expect(passes(ask(RouteWish.fastest, const [north, east, drive]), 1500, 0), isTrue);
    });

    test('the way back is not taken round a block either', () {
      const block = TestWay(5, [(0, 1100), (100, 1100), (100, 900), (0, 900)], tags: {'highway': 'residential'});
      final back = [at(0, 1050), at(0, 0)];
      expect(passes(ask(RouteWish.shortest, const [north, east, on, block]), 1500, 0), isTrue);
      expect(passes(ask(RouteWish.shortest, const [north, east, on, block], back: back), 1500, 4000), isTrue);
    });
  });

  group('silent servers', () {
    test('the phone answers after the head start, the next time at once', () async {
      writePack(file, const [north, east, on]);
      final phone = WishPhone(file);
      var asked = 0;
      final never = Completer<http.Response>();
      final service = RoutingService(
        localRouter: phone,
        client: MockClient((_) {
          asked++;
          return never.future;
        }),
      );
      final r = Rerouter(service, DateTime.now, headStart: const Duration(milliseconds: 300));
      Future<(List<RouteResult>?, int)> run() async {
        final clock = Stopwatch()..start();
        final got = await r.attempt(
          from: at(0, 1050),
          to: at(3000, 0),
          mode: TravelMode.car,
          heading: 90,
          onStart: () {},
          announce: () {},
          rules: RerouteRules(old: _line([at(0, 0), at(3000, 0)]), leaveAlong: 0, heading: 90),
        );
        return (got.routes, clock.elapsedMilliseconds);
      }

      final (first, slow) = await run();
      expect(passes(first!.single, 1500, 4000), isTrue);
      expect(first.single.offline, isTrue);
      expect(slow, inInclusiveRange(290, 3000), reason: 'not the four seconds the servers have else');
      r.again();
      final (second, quick) = await run();
      expect(second, isNotNull);
      expect(quick, lessThan(290));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(asked, 2, reason: 'the servers are still asked: the net may be back');
    });
  });

  group('the car drives on while the route is worked out', () {
    final route = _line([at(0, 0), at(3000, 0)]);

    test('the new route begins where the car is now', () {
      final e = NavigationEngine(_line([at(0, -500), at(0, 0)]));
      e.replaceRoute(route, at: NavigationEngine.placeOn(route, at(600, 3), heading: 0));
      final s = e.update(at(610, 3), speed: 15, heading: 0);
      expect(s.offRoute || s.beside, isFalse);
      expect(route.lineLength - s.remainingDistance, closeTo(610, 5));
      expect(NavigationEngine.placeOn(route, at(600, 200)), isNull);
    });

    test('turning off: the arrow follows the car at once, not the route', () {
      final e = NavigationEngine(route);
      expect(e.update(at(500, 0), speed: 10, heading: 0).beside, isFalse);
      final s = e.update(at(500, 12), speed: 10, heading: 90);
      expect(s.offRoute, isFalse, reason: 'not yet believed');
      expect(s.beside, isTrue);
    });

    testWidgets('in the app: the arrow is not thrown back to the start of the new route', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Completer<http.Response>? wait;
      final asked = <Uri>[];
      final c = NaviController(
        location: TestLocation(),
        storage: StorageService(),
        voice: TestVoice(),
        keepAwake: TestKeepAwake(),
        router: RoutingService(
          client: MockClient((r) {
            asked.add(r.url);
            return wait?.future ?? Future.value(jsonResponse(osrmNorth()));
          }),
        ),
        overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );
      addTearDown(c.dispose);
      LatLng p(double n, double e) => LatLng(50 + n / 111195, 10 + e / (111195 * 0.6428));
      c.applyPosition(p(0, 0), heading: 0, speed: 10);
      await tester.runAsync(() => c.selectPlace(Place(name: 'Ziel', subtitle: '', location: p(2000, 0))));
      c.startNavigation();
      wait = Completer();
      final first = c.engine!.route;
      for (var e = 100; e <= 160; e += 20) {
        c.applyPosition(p(0, e.toDouble()), heading: 90, speed: 10);
      }
      expect(c.rerouting, isTrue);
      expect(c.heading, 90);
      // Two seconds later the car is on the route again that the answer brings.
      for (var n = 100; n <= 300; n += 100) {
        c.applyPosition(p(n.toDouble(), 160), heading: 0, speed: 20);
      }
      wait.complete(jsonResponse(osrmNorth(east: 160)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(c.engine!.route, isNot(first));
      expect(c.nav!.offRoute, isFalse);
      expect(c.along, closeTo(300, 20));
      await tester.pump(const Duration(seconds: 40));
    });
  });
}
