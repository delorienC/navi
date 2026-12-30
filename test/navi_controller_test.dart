import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_request.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/drive_hints.dart';
import 'package:navi/logic/drive_hints_feed.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_offline.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_camera.dart';
import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

/// A position 700 m east of the route.
const _lost = LatLng(50.0, 10.01);

const _metre = 1 / 111195.0;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestLocation location;
  late TestVoice voice;
  late TestKeepAwake awake;
  late DateTime now;
  late List<Uri> routeRequests;
  late Future<http.Response> Function(http.Request) routeAnswer;
  late Future<http.Response> Function(http.Request) searchAnswer;
  late NaviController c;
  late List<CameraRequest> camera;

  http.Client client() => MockClient((request) async {
    if (request.url.host.contains('photon') || request.url.host.contains('nominatim')) {
      return searchAnswer(request);
    }
    routeRequests.add(request.url);
    return routeAnswer(request);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    location = TestLocation();
    voice = TestVoice();
    awake = TestKeepAwake();
    now = DateTime(2026, 12, 21, 9);
    routeRequests = [];
    camera = [];
    routeAnswer = (_) async => jsonResponse(osrmNorth());
    searchAnswer = (_) async => jsonResponse({'features': []});
    c = NaviController(
      location: location,
      geocoder: GeocodingService(client: client()),
      router: RoutingService(client: client()),
      storage: StorageService(),
      voice: voice,
      keepAwake: awake,
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      now: () => now,
      arrivalTimeout: const Duration(milliseconds: 60),
    )..onCamera = camera.add;
  });

  tearDown(() => c.dispose());

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 10));

  Future<void> startDriving() async {
    c.applyPosition(_start);
    await c.selectPlace(_goal);
    c.startNavigation();
    await idle(); // the way back is asked for once, in the background
  }

  /// Drives north along the route up to [metres], one fix every 100 m.
  void driveTo(double metres) {
    var time = DateTime(2026);
    for (var m = 100.0; m <= metres; m += 100) {
      time = time.add(const Duration(seconds: 7));
      c.applyPosition(LatLng(50 + m * _metre, 10.0), speed: 14, accuracy: 5, heading: 0, time: time);
    }
  }

  void driveOffRoute({double? heading}) {
    for (var i = 0; i < 3; i++) {
      c.applyPosition(_lost, speed: 10, accuracy: 5, heading: heading);
    }
  }

  int primaryAsks() => routeRequests.where((u) => u.host == 'routing.openstreetmap.de').length;

  test('on the route the arrow follows the road, not a wrong GPS course', () async {
    await startDriving();
    // The route leads north; the GPS claims east.
    c.applyPosition(LatLng(50 + 100 * _metre, 10.0), speed: 14, accuracy: 5, heading: 90);
    expect(c.heading, 0);
  });

  group('route', () {
    test('a chosen place gets a route and goes into the history', () async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      await idle();
      expect(c.routes, hasLength(1));
      expect(c.routeError, isNull);
      expect(c.search.recent.single.name, 'Ziel');
      expect(camera.map((r) => r.action), contains(CameraAction.fitRoute));
    });

    test('a refusing server shows an error and no route', () async {
      routeAnswer = (_) async => http.Response('', 500);
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      expect(c.routes, isEmpty);
      expect(c.routeError, contains('500'));
      expect(c.routing, isFalse);
    });

    test('a late answer for the old way of travelling does not replace the new one', () async {
      final car = Completer<http.Response>();
      routeAnswer = (r) =>
          r.url.path.contains('routed-car') ? car.future : Future.value(jsonResponse(osrmNorth(end: 50.01)));
      c.applyPosition(_start);
      final first = c.selectPlace(_goal);
      await idle();
      c.setMode(TravelMode.bike);
      await idle();
      expect(c.routes.single.mode, TravelMode.bike);
      car.complete(jsonResponse(osrmNorth()));
      await first;
      await idle();
      expect(c.routes.single.mode, TravelMode.bike);
      expect(c.routing, isFalse);
    });

    test('a route that waited for the first position is fetched when it comes', () async {
      await c.startLocation();
      await c.selectPlace(_goal);
      expect(c.routeError, 'Warte auf GPS-Position …');
      c.applyPosition(_start);
      await idle();
      expect(c.routes, hasLength(1));
    });

    test('closing the destination drops an answer that is still on its way', () async {
      final slow = Completer<http.Response>();
      routeAnswer = (_) => slow.future;
      c.applyPosition(_start);
      final pending = c.selectPlace(_goal);
      await idle();
      c.closeDestination();
      slow.complete(jsonResponse(osrmNorth()));
      await pending;
      expect(c.routes, isEmpty);
      expect(c.dest, isNull);
    });
  });

  group('new route while driving', () {
    test('without a connection the old route stays and it is said once', () async {
      await startDriving();
      routeAnswer = (_) async => throw const SocketException('no network');
      driveOffRoute();
      await idle();
      expect(c.rerouteFailed, isTrue);
      expect(c.rerouting, isFalse);
      expect(c.routes, hasLength(1));
      expect(c.nav!.offRoute, isTrue);
      now = now.add(const Duration(seconds: 9));
      c.applyPosition(_lost, speed: 10, accuracy: 5);
      await idle();
      expect(primaryAsks(), greaterThan(1));
      expect(voice.said.where((t) => t == OfflineTexts.reroutingSpoken), hasLength(1));
    });

    test('the wait between tries grows from 8 to 16 to 32 seconds', () async {
      await startDriving();
      routeAnswer = (_) async => throw const SocketException('no network');
      routeRequests.clear();
      driveOffRoute();
      await idle();
      final asks = <int>[primaryAsks()];

      Future<void> after(int seconds) async {
        now = now.add(Duration(seconds: seconds));
        c.applyPosition(_lost, speed: 10, accuracy: 5);
        await idle();
        asks.add(primaryAsks());
      }

      await after(7); // 7 s: too early
      await after(2); // 9 s: second try
      await after(15); // 24 s: too early (16 s wait)
      await after(2); // 26 s: third try
      await after(31); // 57 s: too early (32 s wait)
      await after(2); // 59 s: fourth try
      await after(31); // 90 s: too early (still 32 s)
      await after(2); // 92 s: fifth try
      expect(asks, [1, 1, 2, 2, 3, 3, 4, 4, 5]);
    });

    test('a server that refuses the driving direction is asked again without it', () async {
      await startDriving();
      routeAnswer = (r) async =>
          r.url.queryParameters.containsKey('bearings') ? http.Response('', 400) : jsonResponse(osrmNorth(end: 50.012));
      routeRequests.clear();
      driveOffRoute(heading: 0);
      await idle();
      expect(routeRequests.any((u) => u.queryParameters.containsKey('bearings')), isTrue);
      expect(routeRequests.last.queryParameters.containsKey('bearings'), isFalse);
      expect(c.rerouteFailed, isFalse);
      expect(c.engine!.route.lineLength, lessThan(1500));
    });

    test('a new route replaces the old one and the failure is forgotten', () async {
      await startDriving();
      routeAnswer = (_) async => throw const SocketException('no network');
      driveOffRoute();
      await idle();
      expect(c.rerouteFailed, isTrue);
      routeAnswer = (_) async => jsonResponse(osrmNorth(end: 50.012));
      now = now.add(const Duration(seconds: 9));
      c.applyPosition(_lost, speed: 10, accuracy: 5);
      await idle();
      expect(c.rerouteFailed, isFalse);
      expect(c.engine!.route.lineLength, lessThan(1500));
    });
  });

  group('arrival', () {
    test('the GPS slows down, the screen may sleep, the navigation ends by itself', () async {
      await startDriving();
      expect(location.asked.last, isTrue);
      expect(awake.changes.last, isTrue);
      driveTo(2000);
      expect(c.nav!.arrived, isTrue);
      expect(location.asked.last, isFalse);
      expect(awake.changes.last, isFalse);
      expect(c.navigating, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(c.navigating, isFalse);
      expect(c.dest, isNull);
    });

    test('the camera test ends with the arrival, not only when the navigation is ended', () async {
      final camera = FakeCamera();
      final watch = CameraWatch(camera, read: (_, _) async => const [])
        ..attach(c)
        ..use(true);
      addTearDown(watch.dispose);
      await startDriving();
      driveTo(1000);
      await idle();
      expect(camera.running, isTrue);
      driveTo(2000);
      expect(c.nav!.arrived, isTrue);
      expect(camera.running, isFalse);
    });

    test('before arriving nothing is slowed down', () async {
      await startDriving();
      driveTo(1000);
      expect(c.nav!.arrived, isFalse);
      expect(location.asked, [true]);
      expect(awake.changes, [true]);
    });

    test('ending the navigation by hand cancels the timer of the old one', () async {
      await startDriving();
      driveTo(2000);
      c.stopNavigation();
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(c.navigating, isTrue);
    });
  });

  group('search', () {
    test('suggestions failing while typing say so; Enter asks the other service', () async {
      searchAnswer = (r) async => r.url.host.contains('photon')
          ? http.Response('', 503)
          : jsonResponse([
              {'name': 'Rathaus', 'display_name': 'Rathaus, Stadt', 'lat': '50.0', 'lon': '10.0'},
            ]);
      await c.search.run('Rathaus');
      expect(c.search.error, contains('Suchen'));
      c.search.submit('Rathaus');
      await idle();
      expect(c.search.results.single.name, 'Rathaus');
      expect(c.search.error, isNull);
    });

    test('no connection is told as such', () async {
      searchAnswer = (_) async => throw const SocketException('no network');
      await c.search.run('Rathaus');
      expect(c.search.offline, isTrue);
      expect(c.search.error, OfflineTexts.searchNoState); // nothing saved fits, no state loaded
    });

    test('a server error on a sent search is not called a missing connection', () async {
      searchAnswer = (_) async => http.Response('', 503);
      await c.search.run('Rathaus', submitted: true);
      expect(c.search.error, contains('Versuch es später'));
    });

    test('clearing the field drops late hits', () async {
      final late = Completer<http.Response>();
      searchAnswer = (_) => late.future;
      final pending = c.search.run('Rathaus');
      c.search.clear();
      late.complete(
        jsonResponse({
          'features': [
            {
              'geometry': {
                'coordinates': [10.0, 50.0],
              },
              'properties': {'name': 'Rathaus'},
            },
          ],
        }),
      );
      await pending;
      expect(c.search.results, isEmpty);
    });

    test('clearing the history keeps home and work', () async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      await c.saveFavorite(home: true);
      await idle();
      expect(c.search.recent, isNotEmpty);
      await c.search.clearHistory();
      expect(c.search.recent, isEmpty);
      expect(c.search.home?.name, 'Ziel');
      expect(await StorageService().recent(), isEmpty);
    });

    test('a broken entry in the store does not stop the route', () async {
      SharedPreferences.setMockInitialValues({
        'recent_places': ['{kaputt'],
      });
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      await idle();
      expect(c.routes, hasLength(1));
      await c.loadStored();
      expect(c.search.recent, isEmpty);
    });
  });

  group('simulation', () {
    test('drives along the route and ignores the real GPS meanwhile', () async {
      await c.startLocation();
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation(simulate: true);
      expect(c.simulating, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(c.me!.latitude, greaterThan(50.0));
      final before = c.me;
      location.feed.add(testPosition(50.0, 10.05));
      await idle();
      expect(c.me, before);
    });
  });

  group('own speed limit', () {
    test('a tapped sign is kept while driving and after a new route, and ends with the navigation', () async {
      await startDriving();
      c.limits.tapSign(80);
      await idle();
      expect(c.limits.shownLimit, 80);
      expect((await StorageService().ownLimit())?.sign, 80);
      driveTo(300);
      expect(c.limits.shownLimit, 80);
      c.stopNavigation();
      await idle();
      expect(c.limits.own.active, isFalse);
      expect(await StorageService().ownLimit(), isNull);
    });

    test('the controller tells its listeners when the sign is tapped', () async {
      await startDriving();
      var calls = 0;
      c.addListener(() => calls++);
      c.limits.tapSign(70);
      expect(calls, greaterThan(0));
    });
  });

  test('while driving the drive hints get the speed and every new position', () async {
    final hints = _SpyHints();
    addTearDown(hints.dispose);
    await startDriving();
    driveTo(300);
    feedDriveHints(c, hints);
    expect(hints.running, isTrue);
    expect(hints.positions.single.latitude, closeTo(50 + 300 * _metre, 1e-9));
    expect(hints.speeds.single, 14);
    c.stopNavigation();
    feedDriveHints(c, hints);
    expect(hints.running, isFalse);
  });
}

class _SpyHints extends DriveHints {
  final positions = <LatLng>[];
  final speeds = <double>[];

  _SpyHints() : super(accelerometer: () => const Stream.empty(), gyroscope: () => const Stream.empty());

  @override
  void position(LatLng pos) => positions.add(pos);

  @override
  void speed(double ms) => speeds.add(ms);
}
