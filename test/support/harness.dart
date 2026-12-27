import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/return_route.dart';
import 'package:navi/main.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import 'fakes.dart';
import 'memory_dir.dart';

class _FakeWakelock extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
}

class FakeGeolocator extends GeolocatorPlatform {
  final positions = StreamController<Position>.broadcast();
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async => null;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) => positions.stream;
}

/// The answer of the servers in the screen tests; replaceable per test.
class FakeServers {
  /// Autobahn API lists by road and list, e.g. `A8/closure`.
  final Map<String, Object> autobahn = {};
  int routeRequests = 0;
  bool photonDown = false;

  /// Overpass elements (roads) along the test route; none by default.
  List<Object> overpassWays = [];

  /// The road number of the first route step; a motorway number by default.
  String? routeRef = 'A 8';

  http.Response answer(http.Request request) {
    final host = request.url.host;
    if (request.url.path.contains('/route/')) routeRequests++;
    if (host.startsWith('tile')) return http.Response('', 404);
    if (host.contains('overpass')) return jsonResponse({'elements': overpassWays});
    if (host == 'verkehr.autobahn.de') {
      final parts = request.url.pathSegments;
      final key = '${parts[parts.length - 3]}/${parts.last}';
      return jsonResponse(autobahn[key] ?? {parts.last: []});
    }
    if (host.contains('photon')) {
      if (photonDown) return http.Response('', 503);
      return jsonResponse({
        'features': [
          {
            'geometry': {'coordinates': [10.0, 50.01]},
            'properties': {'name': 'Testort'},
          }
        ]
      });
    }
    Map<String, Object> step(String type, double lat, [String? ref]) => {
          'distance': 0,
          'duration': 0,
          'name': 'Ringstraße',
          'ref': ?ref,
          'maneuver': {'type': type, 'location': [10.0, lat]},
        };
    return jsonResponse({
      'code': 'Ok',
      'routes': [
        {
          'distance': 1112,
          'duration': 100,
          'geometry': {
            'coordinates': [[10.0, 50.0], [10.0, 50.01]]
          },
          'legs': [
            {
              'steps': [step('depart', 50, routeRef), step('arrive', 50.01)]
            }
          ],
        }
      ],
    });
  }
}

/// A closure on the route in the shape of the Autobahn API (the real answers
/// in the fixtures hold no closure near the test route).
Map<String, Object> closureAnswer() => {
      'closure': [
        {
          'identifier': 'TEST_CLOSURE_1',
          'isBlocked': 'true',
          'future': false,
          'title': 'A8 | Teststrecke',
          'subtitle': ' Nord -> Süd',
          'startTimestamp': '2026-12-21T06:54:00+01:00',
          'coordinate': {'lat': 50.004, 'long': 10.0},
          'description': ['Vollsperrung'],
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [10.0, 50.003],
              [10.0, 50.004],
              [10.0, 50.006],
              [10.0, 50.007],
            ]
          },
        }
      ]
    };

/// Starts the app with fake GPS and servers and runs [body].
Future<void> runNavi(
  WidgetTester tester,
  Size size,
  FakeServers servers,
  Future<void> Function(FakeGeolocator gps, Future<void> Function() settle) body, {
  Map<String, Object> prefs = const {'note_settings': '{"ask":false,"send":false}'},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  if (ReturnRoutes.overrideDir == null) {
    ReturnRoutes.overrideDir = MemoryDir(); // a phone has a folder, the tests have none
    addTearDown(() => ReturnRoutes.overrideDir = null);
  }
  final geolocator = FakeGeolocator();
  GeolocatorPlatform.instance = geolocator;
  wakelockPlusPlatformInstance = _FakeWakelock();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final printed = <String>[];
  await runZoned(
    () => http.runWithClient(() async {
      await tester.pumpWidget(const NaviApp());
      await settle();
      await body(geolocator, settle);
      await tester.pumpWidget(const SizedBox());
    }, () => MockClient((request) async => servers.answer(request))),
    zoneSpecification: ZoneSpecification(print: (_, _, _, line) => printed.add(line)),
  );
  // The only thing printed may be the notice of flutter_map about the OSM tile servers.
  final rest = printed
      .join('\n')
      .replaceAll(RegExp(r'\S*\[flutter_map\][\s\S]*?about this warning'), '')
      .trim();
  expect(rest, isEmpty);
}

/// Ends the navigation the way a user does: tap the end button, then answer
/// the question with "Ja, beenden".
Future<void> endNavigation(WidgetTester tester, Future<void> Function() settle) async {
  await tester.tap(find.byType(EndButton).first, warnIfMissed: true);
  await settle();
  await tester.tap(find.text('Ja, beenden'));
  await settle();
}

/// Opens the menu at the top left of the map, so its entries can be tapped.
Future<void> openMenu(WidgetTester tester, Future<void> Function() settle) async {
  await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
  await settle();
}

Position fix(double lat, double lon, {double speed = 0}) => Position(
      latitude: lat,
      longitude: lon,
      timestamp: DateTime(2026),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: speed,
      speedAccuracy: 0,
    );

String jsonText(Object o) => jsonEncode(o);
