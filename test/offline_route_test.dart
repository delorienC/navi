import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/destination_planner.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/return_route.dart';
import 'package:navi/models.dart';
import 'package:navi/services/map_tiles.dart';
import 'package:navi/widgets/destination_sheet.dart';
import 'package:navi/widgets/navi_map.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/status_strips.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_offline.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/memory_dir.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10.0);
final _start = _at(0);
final _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: _at(4000));

/// An OSRM answer for a straight road north between two places, with a turn
/// every kilometre.
Map<String, dynamic> _straight(LatLng from, LatLng to) {
  final north = to.latitude > from.latitude;
  final len = (to.latitude - from.latitude).abs() / _metre;
  final mid = LatLng((from.latitude + to.latitude) / 2, 10.0);
  Map<String, Object> step(String type, LatLng at, double d, [String? mod]) => {
        'distance': d,
        'duration': d / 14,
        'name': north ? 'Hinweg' : 'Rückweg',
        'maneuver': {
          'type': type,
          'modifier': ?mod,
          'location': [at.longitude, at.latitude],
        },
      };
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': len,
        'duration': len / 14,
        'geometry': {
          'coordinates': [
            [from.longitude, from.latitude],
            [mid.longitude, mid.latitude],
            [to.longitude, to.latitude],
          ]
        },
        'legs': [
          {
            'steps': [
              step('depart', from, len / 2),
              step('turn', mid, len / 2, 'left'),
              step('arrive', to, 0),
            ]
          }
        ],
      }
    ],
  };
}

class _NoCache implements MapCachingProvider {
  @override
  bool get isSupported => false;
  @override
  Future<CachedMapTile?> getTile(String url) async => null;
  @override
  Future<void> putTile(
      {required String url, required CachedMapTileMetadata metadata, Uint8List? bytes}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryDir dir;
  late NaviController c;
  late TestVoice voice;
  late bool online;
  late List<Uri> routeRequests;

  LatLng coordOf(String s) {
    final p = s.split(',');
    return LatLng(double.parse(p[1]), double.parse(p[0]));
  }

  http.Client client() => MockClient((r) async {
        if (r.url.host.contains('photon') || r.url.host.contains('nominatim')) {
          return jsonResponse({'features': []});
        }
        routeRequests.add(r.url);
        if (!online) throw const SocketException('no network');
        final coords = r.url.pathSegments.last.split(';');
        return jsonResponse(_straight(coordOf(coords.first), coordOf(coords.last)));
      });

  NaviController build() => NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: client()),
        router: RoutingService(client: client()),
        storage: StorageService(),
        voice: voice,
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(
            client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );

  Future<void> idle([int ms = 30]) => Future<void>.delayed(Duration(milliseconds: ms));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = MemoryDir();
    ReturnRoutes.overrideDir = dir;
    DestinationPlanner.retryDelay = (s) => Duration(milliseconds: s * 4);
    voice = TestVoice();
    online = true;
    routeRequests = [];
    c = build();
  });
  tearDown(() {
    c.dispose();
    ReturnRoutes.overrideDir = null;
    DestinationPlanner.retryDelay = (s) => Duration(seconds: s);
  });

  group('a new destination without network', () {
    test('stays, says so once, and the route comes by itself', () async {
      online = false;
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      expect(c.dest, _goal);
      expect(c.waitingForNet, isTrue);
      expect(c.routeError, isNull);
      expect(c.routes, isEmpty);
      expect(voice.said.where((t) => t == OfflineTexts.noNetNewDestinationSpoken), hasLength(1));
      await idle(60); // tries fail, the wait grows
      expect(c.waitingForNet, isTrue);
      expect(voice.said.where((t) => t == OfflineTexts.noNetNewDestinationSpoken), hasLength(1));

      online = true;
      await idle(400);
      expect(c.waitingForNet, isFalse);
      expect(c.routes, hasLength(1));
      expect(c.route!.points.last.latitude, closeTo(_goal.location.latitude, 1e-6));
    });

    test('the waits grow 5, 10, 20, then stay at 30 seconds', () async {
      final waits = <int>[];
      DestinationPlanner.retryDelay = (s) {
        waits.add(s);
        return const Duration(milliseconds: 5);
      };
      online = false;
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      await idle(300);
      expect(waits.take(6), [5, 10, 20, 30, 30, 30]);
    });

    test('a new destination replaces the waiting one and stops its tries', () async {
      online = false;
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.closeDestination();
      expect(c.waitingForNet, isFalse);
      routeRequests.clear();
      await idle(100);
      expect(routeRequests, isEmpty);
    });

    test('an answer of a server that refuses is an error, not waiting', () async {
      c.applyPosition(_start);
      final refusing = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: client()),
        router: RoutingService(client: MockClient((_) async => http.Response('', 500))),
        storage: StorageService(),
        voice: voice,
        keepAwake: TestKeepAwake(),
      );
      addTearDown(refusing.dispose);
      refusing.applyPosition(_start);
      await refusing.selectPlace(_goal);
      expect(refusing.waitingForNet, isFalse);
      expect(refusing.routeError, isNotNull);
    });
  });

  group('the way back saved on the phone', () {
    Future<void> driveThere() async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
      await idle();
    }

    test('one request when the navigation starts, from the goal to the start', () async {
      routeRequests.clear();
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      routeRequests.clear();
      c.startNavigation();
      await idle();
      expect(routeRequests, hasLength(1));
      final coords = routeRequests.single.pathSegments.last.split(';');
      expect(coordOf(coords.first).latitude, closeTo(_goal.location.latitude, 1e-5));
      expect(coordOf(coords.last).latitude, closeTo(_start.latitude, 1e-5));
      expect(dir.files, contains('return_route.json'));
    });

    test('without network a destination near the start gets the saved way', () async {
      await driveThere();
      c.stopNavigation();
      online = false;
      // now at the goal, home is where the drive began
      c.applyPosition(_goal.location);
      await c.selectPlace(Place(name: 'Zuhause', subtitle: '', location: _at(80)));
      expect(c.waitingForNet, isTrue);
      final r = c.route!;
      expect(r.stored, isTrue);
      expect(r.points.first.latitude, closeTo(_goal.location.latitude, 1e-4));
      expect(r.points.last.latitude, closeTo(_at(80).latitude, 1e-4));
      expect(r.steps.first.maneuver.type, 'depart');
      expect(r.steps.last.maneuver.type, 'arrive');
    });

    test('also from the middle of the way: the part from here to the place', () async {
      await driveThere();
      c.stopNavigation();
      online = false;
      c.applyPosition(_at(3000)); // standing on the way back
      await c.selectPlace(Place(name: 'Ort', subtitle: '', location: _at(1000)));
      final r = c.route!;
      expect(r.stored, isTrue);
      expect(r.lineLength, closeTo(2000, 30));
    });

    test('not used for a place far from the way, from a car off the way, or in another mode', () async {
      await driveThere();
      c.stopNavigation();
      online = false;
      c.applyPosition(LatLng(_at(3000).latitude, 10.01)); // 700 m beside the way
      await c.selectPlace(Place(name: 'Ort', subtitle: '', location: _at(1000)));
      expect(c.routes, isEmpty);
      c.applyPosition(_at(3000));
      await c.selectPlace(Place(name: 'Weit weg', subtitle: '', location: LatLng(51, 11)));
      expect(c.routes, isEmpty);
      expect(c.waitingForNet, isTrue);
      c.setMode(TravelMode.bike);
      await idle();
      c.applyPosition(_at(3000));
      await c.selectPlace(Place(name: 'Ort', subtitle: '', location: _at(1000)));
      expect(c.routes, isEmpty);
    });

    test('a fresh route replaces the saved one when the network is back', () async {
      await driveThere();
      c.stopNavigation();
      online = false;
      c.applyPosition(_goal.location);
      await c.selectPlace(Place(name: 'Zuhause', subtitle: '', location: _at(80)));
      expect(c.route!.stored, isTrue);
      c.startNavigation();
      expect(c.engine!.route.stored, isTrue);
      online = true;
      await idle(400);
      expect(c.waitingForNet, isFalse);
      expect(c.route!.stored, isFalse);
      expect(c.engine!.route.stored, isFalse);
    });

    test('a broken file counts as none', () async {
      dir.files['return_route.json'] = 'not json';
      online = false;
      c.applyPosition(_goal.location);
      await c.selectPlace(Place(name: 'Zuhause', subtitle: '', location: _at(80)));
      expect(c.routes, isEmpty);
      expect(c.waitingForNet, isTrue);
    });

    test('the file survives a restart', () async {
      await driveThere();
      c.dispose();
      c = build();
      online = false;
      c.applyPosition(_goal.location);
      await c.selectPlace(Place(name: 'Zuhause', subtitle: '', location: _at(80)));
      expect(c.route!.stored, isTrue);
    });
  });

  group('what the driver sees', () {
    // Tiles come from a fake, so no real request and no timer is left over.
    final tilePng = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
    setUp(() {
      MapTiles.shared = MapTiles(
        cache: _NoCache(),
        client: MockClient((_) async => http.Response.bytes(tilePng, 200)),
      );
    });
    tearDown(() {
      MapTiles.shared.dispose();
      MapTiles.shared = null;
    });

    Future<void> pump(WidgetTester t, Widget child) async {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))));
    }

    Future<void> startSaved(WidgetTester t) async {
      await t.runAsync(() async {
        c.applyPosition(_start);
        await c.selectPlace(_goal);
        c.startNavigation();
        await idle();
        c.stopNavigation();
        online = false;
        c.applyPosition(_goal.location);
        await c.selectPlace(Place(name: 'Zuhause', subtitle: '', location: _at(80)));
        c.startNavigation();
      });
    }

    testWidgets('a saved route has its strip, a fresh one has none', (t) async {
      await startSaved(t);
      await pump(t, StatusStrips(controller: c, onOpen: (_) {}));
      expect(find.text(OfflineTexts.savedTitle), findsOneWidget);
      expect(find.text(OfflineTexts.savedDetail), findsOneWidget);
      online = true;
      await t.runAsync(() => idle(400));
      await pump(t, StatusStrips(controller: c, onOpen: (_) {}));
      expect(find.text(OfflineTexts.savedTitle), findsNothing);
      await t.pump(const Duration(seconds: 8)); // the time of the first strip runs out
    });

    testWidgets('no new route without network: the strip says "Kein Netz"', (t) async {
      await t.runAsync(() async {
        c.applyPosition(_start);
        await c.selectPlace(_goal);
        c.startNavigation();
        await idle();
        online = false;
        // 700 m beside the road, three fixes: off the route
        for (var i = 0; i < 3; i++) {
          c.applyPosition(LatLng(_at(500).latitude, 10.01), speed: 10, accuracy: 5);
        }
        await idle();
      });
      expect(c.rerouteFailed, isTrue);
      await pump(t, StatusStrips(controller: c, onOpen: (_) {}));
      expect(find.text(OfflineTexts.noNetTitle), findsOneWidget);
      expect(find.text(OfflineTexts.noNetDetail), findsOneWidget);
    });

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('the old line is gone as soon as the route is left', (t) async {
      await t.runAsync(() async {
        c.applyPosition(_start);
        await c.selectPlace(_goal);
        c.startNavigation();
        await idle();
      });
      int lines() => t.widgetList<PolylineLayer>(find.byType(PolylineLayer)).fold(
          0, (n, l) => n + l.polylines.where((p) => p.color == routeBlue).length);
      Future<void> map() => pump(
          t,
          SizedBox(
              height: 400,
              child: NaviMap(
                controller: c,
                mapController: MapController(),
                onReady: () {},
                onMoved: (_, _) {},
                onTap: () {},
                onTrafficTap: (_) {},
              )));
      await map();
      expect(lines(), 1);
      online = false;
      await t.runAsync(() async {
        for (var i = 0; i < 3; i++) {
          c.applyPosition(LatLng(_at(500).latitude, 10.01), speed: 10, accuracy: 5);
        }
        await idle();
      });
      await t.pump();
      await map();
      expect(lines(), 0);
      await close(t);
    });

    testWidgets('the map asks the tile provider that has coarse tiles to fall back on', (t) async {
      await pump(
          t,
          SizedBox(
              height: 400,
              child: NaviMap(
                controller: c,
                mapController: MapController(),
                onReady: () {},
                onMoved: (_, _) {},
                onTap: () {},
                onTrafficTap: (_) {},
              )));
      expect(t.widget<TileLayer>(find.byType(TileLayer)).tileProvider, isA<CoarseTileProvider>());
      await close(t);
    });

    testWidgets('the preview says "Kein Netz" while waiting, and marks a saved route', (t) async {
      Widget sheet() => SizedBox(
          height: 600, child: DestinationSheet(controller: c, onSaved: (_) {}, onShowStep: (_) {}));
      await t.runAsync(() async {
        online = false;
        c.applyPosition(_start);
        await c.selectPlace(_goal);
      });
      await pump(t, sheet());
      expect(find.text(OfflineTexts.noNetTitle), findsOneWidget);
      expect(find.text(OfflineTexts.noNetDetail), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      c.closeDestination();
      await t.runAsync(() async {
        online = true;
        c.applyPosition(_start);
        await c.selectPlace(_goal);
        c.startNavigation();
        await idle();
        c.stopNavigation();
        online = false;
        c.applyPosition(_goal.location);
        await c.selectPlace(Place(name: 'Zuhause', subtitle: '', location: _at(80)));
      });
      await pump(t, sheet());
      expect(find.text(OfflineTexts.savedTitle), findsOneWidget);
      expect(find.text(OfflineTexts.noNetTitle), findsNothing);
      c.closeDestination();
      await close(t);
    });
  });

  group('after leaving the route', () {
    /// Two answers: the first turns round after 100 m, the second goes on.
    Map<String, dynamic> twoRoutes(LatLng from, LatLng to) {
      Map<String, dynamic> route(List<LatLng> pts, List<Map<String, dynamic>> steps) => {
            'distance': 3000.0,
            'duration': 200.0,
            'geometry': {
              'coordinates': [for (final p in pts) [p.longitude, p.latitude]]
            },
            'legs': [
              {'steps': steps}
            ],
          };
      Map<String, dynamic> step(String type, LatLng at, {String? modifier}) => {
            'distance': 1500.0,
            'duration': 100.0,
            'name': 'Weg',
            'maneuver': {
              'type': type,
              'modifier': ?modifier,
              'location': [at.longitude, at.latitude],
            },
          };
      final back = LatLng(from.latitude - 200 * _metre, from.longitude);
      return {
        'code': 'Ok',
        'routes': [
          route([from, back, to], [step('depart', from), step('turn', back, modifier: 'uturn'), step('arrive', to)]),
          route([from, to], [step('depart', from), step('arrive', to)]),
        ],
      };
    }

    late List<Uri> asked;

    setUp(() {
      asked = [];
      c.dispose();
      final client = MockClient((r) async {
        if (r.url.host.contains('photon') || r.url.host.contains('nominatim')) {
          return jsonResponse({'features': []});
        }
        final coords = r.url.pathSegments.last.split(';');
        final from = coordOf(coords.first), to = coordOf(coords.last);
        if (r.url.queryParameters.containsKey('bearings')) {
          asked.add(r.url);
          return jsonResponse(twoRoutes(from, to));
        }
        return jsonResponse(_straight(from, to));
      });
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: client),
        router: RoutingService(client: client),
        storage: StorageService(),
        voice: voice,
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(
            client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );
    });

    test('a route that turns round is not taken while another one is there', () async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
      await idle();
      for (var m = 100.0; m <= 1000; m += 100) {
        c.applyPosition(_at(m), speed: 14, accuracy: 5, heading: 0);
      }
      // turn off to the east, three fixes
      for (var i = 1; i <= 3; i++) {
        c.applyPosition(LatLng(_at(1000).latitude, 10 + 0.002 * i), speed: 10, accuracy: 5, heading: 90);
      }
      await idle();
      expect(asked, isNotEmpty);
      expect(asked.first.queryParameters['alternatives'], 'true');
      final steps = c.engine!.route.steps.map((s) => s.maneuver.modifier);
      expect(steps, isNot(contains('uturn')));
      expect(c.rerouteFailed, isFalse);
      expect(voice.said, contains(OfflineTexts.reroutingSpoken));
      expect(voice.said, contains(OfflineTexts.reroutedSpoken));
      expect(voice.said.where((t) => t.toLowerCase().contains('wenden') || t.toLowerCase().contains('zurück')),
          isEmpty);
    });
  });
}

