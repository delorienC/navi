import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/exit_detour.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/models.dart';
import 'package:navi/services/exit_service.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/widgets/detour_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(
  name: 'Ziel',
  subtitle: 'Stadt',
  location: LatLng(50.018, 10.0),
);
const _metre = 1 / 111195.0;

/// The motorway north: 2 km, road number "A 1".
const _straight = [
  [10.0, 50.0],
  [10.0, 50.009],
  [10.0, 50.018],
];

/// Leaves at the ramp 800 m up the motorway and goes round to the east.
const _viaRamp = [
  [10.0, 50.0],
  [10.0, 50.0072],
  [10.0006, 50.0076],
  [10.0012, 50.008],
  [10.01, 50.012],
  [10.0, 50.018],
];

/// Leaves at the ramp but drives back on the stretch up to the next junction.
const _backToJam = [
  [10.0, 50.0],
  [10.0, 50.0072],
  [10.0006, 50.0076],
  [10.0012, 50.008],
  [10.0006, 50.0095],
  [10.0, 50.0098],
  [10.0, 50.018],
];

/// Leaves at the ramp, rejoins at the junction at 1.4 km, after the jam point.
const _viaRampAndBack = [
  [10.0, 50.0],
  [10.0, 50.0072],
  [10.0006, 50.0076],
  [10.0012, 50.008],
  [10.0012, 50.0118],
  [10.0, 50.0126],
  [10.0, 50.018],
];

/// An OSRM answer; the stops in [stops] (indexes into [pts]) split the legs.
Map<String, dynamic> _osrm(
  List<List<double>> pts, {
  List<int> stops = const [],
  double distance = 2000,
  String? ref,
}) {
  Map<String, Object?> step(String type, List<double> at) => {
    'distance': 100,
    'duration': 7,
    'name': 'Weg',
    'ref': ref,
    'maneuver': {'type': type, 'location': at},
  };
  final cuts = [0, ...stops, pts.length - 1];
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': distance,
        'duration': 143.0,
        'geometry': {'coordinates': pts},
        'legs': [
          for (var i = 0; i < cuts.length - 1; i++)
            {
              'steps': [
                step('depart', pts[cuts[i]]),
                if (i == 0 && stops.isNotEmpty) step('off ramp', pts[1]),
                step('arrive', pts[cuts[i + 1]]),
              ],
            },
        ],
      },
    ],
  };
}

String _junction(double lat, {String? ref, bool exit = true, bool entry = false}) {
  final node = {
    'type': 'node',
    'id': (lat * 1e6).round(),
    'lat': lat,
    'lon': 10.0,
    'tags': {'highway': 'motorway_junction', 'ref': ?ref},
  };
  final ramp = {
    'type': 'way',
    'id': (lat * 1e6).round() + 1,
    'tags': {'highway': 'motorway_link', 'oneway': 'yes'},
    'geometry': [
      {'lat': lat, 'lon': 10.0},
      {'lat': lat + 0.0004, 'lon': 10.0006},
      {'lat': lat + 0.0008, 'lon': 10.0012},
    ],
  };
  final join = {
    'type': 'way',
    'id': (lat * 1e6).round() + 2,
    'tags': {'highway': 'motorway_link', 'oneway': 'yes'},
    'geometry': [
      {'lat': lat - 0.0008, 'lon': 10.0012},
      {'lat': lat - 0.0004, 'lon': 10.0006},
      {'lat': lat, 'lon': 10.0},
    ],
  };
  return jsonEncode({
    'elements': [node, if (exit) ramp, if (entry) join],
  });
}

Map<String, dynamic> _merge(List<String> answers) => {
  'elements': [for (final a in answers) ...(jsonDecode(a)['elements'] as List)],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('junctions along a route', () {
    final route = RoutingService.parseOsrm(
      _osrm(_straight),
      TravelMode.car,
    ).first;
    final near = ExitService.parse(_junction(50.0027, ref: '11'))
        .first; // 300 m
    final far = ExitService.parse(_junction(50.0072, ref: '12')).first; // 800 m

    test('the ramp starts at its junction and is read', () {
      expect(far.ref, '12');
      expect(far.hasExit, isTrue);
      expect(
        ExitService.parse(_junction(50.0072, exit: false)).first.hasExit,
        isFalse,
      );
    });

    test('only junctions at least 300 m ahead count, nearest first', () {
      final ahead = junctionsOnRoute(
        route,
        [far, near],
        100 + exitMinAhead,
        15000,
      );
      expect(ahead.map((e) => e.junction.ref), ['12']);
      final all = junctionsOnRoute(route, [far, near], 0, 15000);
      expect(all.map((e) => e.junction.ref), ['11', '12']);
    });

    test('an exit of the other carriageway is not on the way', () {
      final other = ExitService.parse(
        jsonEncode({
          'elements': [
            {'type': 'node', 'id': 1, 'lat': 50.0072, 'lon': 10.0, 'tags': {}},
            {
              'type': 'way',
              'id': 2,
              'tags': {'highway': 'motorway_link'},
              'geometry': [
                {'lat': 50.0072, 'lon': 10.0},
                {'lat': 50.0064, 'lon': 10.0006},
              ],
            },
          ],
        }),
      ).first;
      expect(junctionsOnRoute(route, [other], 0, 15000), isEmpty);
    });
  });

  group('a jam on the motorway', () {
    late Future<http.Response> Function(http.Request) router;
    late String Function() overpass;
    late List<Uri> asked;
    late int exitQueries;
    late NaviController c;
    late TestVoice voice;

    int stopsOf(Uri u) => ';'.allMatches(u.path.split('/').last).length + 1;

    setUp(() {
      asked = [];
      exitQueries = 0;
      overpass = () => jsonEncode(
        _merge([
          _junction(50.0027, ref: '11', exit: false),
          _junction(50.0072, ref: '12'),
          _junction(50.0126, ref: '13', exit: false, entry: true),
        ]),
      );
      router = (r) async => jsonResponse(_osrm(_straight, ref: 'A 1'));
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(
          client: MockClient((_) async => jsonResponse({'features': []})),
        ),
        router: RoutingService(
          client: MockClient((r) {
            asked.add(r.url);
            return router(r);
          }),
        ),
        storage: StorageService(),
        voice: voice = TestVoice(),
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(
          client: MockClient((r) async {
            if (r.body.contains('motorway_junction')) exitQueries++;
            return http.Response(overpass(), 200);
          }),
          wait: (_) async {},
        ),
        traffic: TrafficService(
          client: MockClient((_) async => http.Response('[]', 200)),
        ),
      );
    });

    tearDown(() => c.dispose());

    Future<void> drive() async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
      var time = DateTime(2026);
      for (var m = 100.0; m <= 100; m += 100) {
        time = time.add(const Duration(seconds: 7));
        c.applyPosition(
          LatLng(50 + m * _metre, 10.0),
          speed: 14,
          accuracy: 5,
          heading: 0,
          time: time,
        );
      }
    }

    /// Answers a plain request with the motorway only, a request with stops
    /// with [withStops] (by number of stops).
    void answers(Map<int, Map<String, dynamic>> withStops) {
      router = (r) async => jsonResponse(
        withStops[stopsOf(r.url)] ?? _osrm(_straight, ref: 'A 1'),
      );
    }

    test('the route leaves at the first exit 300 m or more ahead', () async {
      answers({
        3: _osrm(_viaRamp, stops: [2], ref: 'A 1'),
      });
      await drive();
      final outcome = await c.reporter.reportBlock(ReportKind.jam);
      expect(outcome, BlockOutcome.exitDetour);
      final n = c.reporter.notice!;
      expect(n.exit!.ref, '12');
      expect(n.exitDistance, closeTo(700, 15));
      expect(detourNoticeText(n), 'Umleitung: Ausfahrt 12 in 700 m');
      expect(n.reportId, isNotNull);
      expect(c.engine!.route, same(c.route));
      // one answer for the whole way, joined at the ramp point
      final stops = asked.last.path.split('/').last.split(';');
      expect(stops.length, 3);
      expect(
        double.parse(stops[1].split(',')[1]),
        closeTo(50.0072 + 0.0008, 0.0006),
      );
    });

    test('the joined route has the exit instruction and one arrival', () async {
      answers({
        3: _osrm(_viaRamp, stops: [2], ref: 'A 1'),
      });
      await drive();
      await c.reporter.reportBlock(ReportKind.jam);
      final types = c.route!.steps.map((s) => s.maneuver.type).toList();
      expect(types, ['depart', 'off ramp', 'arrive']);
      expect(types.where((t) => t == 'arrive').length, 1);
      expect(types.where((t) => t == 'off ramp').length, 1);
      final along = c.route!.steps.map((s) => s.alongRoute).toList();
      expect(along, orderedEquals([...along]..sort()));
    });

    test('the new route is announced, a closure as such', () async {
      answers({3: _osrm(_viaRamp, stops: [2], ref: 'A 1')});
      await drive();
      await c.reporter.reportBlock(ReportKind.closure);
      expect(voice.said, contains('Sperre gemeldet. Umleitung über die nächste Ausfahrt.'));
      expect(
        detourNoticeLabel(c.reporter.notice!),
        startsWith('Sperre gemeldet. Neue Route über die nächste Ausfahrt, Ausfahrt 12'),
      );
    });

    test('a jam is announced as a jam', () async {
      answers({3: _osrm(_viaRamp, stops: [2], ref: 'A 1')});
      await drive();
      await c.reporter.reportBlock(ReportKind.jam);
      expect(voice.said, contains('Stau gemeldet. Umleitung über die nächste Ausfahrt.'));
    });

    test('without an exit ahead the old route stays', () async {
      overpass = () => jsonEncode(_merge([_junction(50.0072, exit: false)]));
      await drive();
      final before = c.route;
      expect(await c.reporter.reportBlock(ReportKind.jam), BlockOutcome.noExit);
      expect(c.route, same(before));
      expect(
        detourNoticeText(c.reporter.notice!),
        'Keine Ausfahrt gefunden. Die Route bleibt.',
      );
      expect(voice.said, contains('Keine Ausfahrt gefunden. Die alte Route bleibt.'));
    });

    test('a failing Overpass counts as no exit', () async {
      overpass = () => 'kaputt';
      await drive();
      expect(await c.reporter.reportBlock(ReportKind.jam), BlockOutcome.noExit);
    });

    test('off the motorway no exit is looked for', () async {
      router = (r) async => jsonResponse(_osrm(_straight));
      await drive();
      expect(
        await c.reporter.reportBlock(ReportKind.jam),
        BlockOutcome.noDetour,
      );
      expect(exitQueries, 0);
    });

    test(
      'back on the motorway before the jam: it joins after the jam',
      () async {
        overpass = () => jsonEncode(
          _merge([
            _junction(50.0072, ref: '12'),
            _junction(50.0126, ref: '13', exit: false, entry: true),
          ]),
        );
        answers({
          3: _osrm(_backToJam, stops: [2], ref: 'A 1'),
          4: _osrm(_viaRampAndBack, stops: [2, 4], ref: 'A 1'),
        });
        await drive();
        expect(
          await c.reporter.reportBlock(ReportKind.jam),
          BlockOutcome.exitDetour,
        );
        expect(stopsOf(asked.last), 4);
        // the second stop is on the ramp of junction 13, not on the motorway
        final join = asked.last.path.split('/').last.split(';')[2].split(',');
        expect(double.parse(join[0]), greaterThan(10.0003));
        expect(double.parse(join[1]), lessThan(50.0126));
      },
    );

    test('if that still passes the jam, it says so', () async {
      overpass = () => jsonEncode(
        _merge([
          _junction(50.0072, ref: '12'),
          _junction(50.0126, ref: '13', exit: false, entry: true),
        ]),
      );
      answers({
        3: _osrm(_backToJam, stops: [2], ref: 'A 1'),
        4: _osrm(_backToJam, stops: [2, 4], ref: 'A 1'),
      });
      await drive();
      final before = c.route;
      expect(
        await c.reporter.reportBlock(ReportKind.jam),
        BlockOutcome.noDetour,
      );
      expect(c.route, same(before));
    });

    test('without a ramp to join again it says so', () async {
      overpass = () => jsonEncode(_merge([_junction(50.0072, ref: '12')]));
      answers({
        3: _osrm(_backToJam, stops: [2], ref: 'A 1'),
      });
      await drive();
      expect(
        await c.reporter.reportBlock(ReportKind.jam),
        BlockOutcome.noDetour,
      );
    });

    test('a detour three times as long as the rest is no detour', () async {
      answers({
        3: _osrm(_viaRamp, stops: [2], distance: 7000, ref: 'A 1'),
      });
      await drive();
      expect(
        await c.reporter.reportBlock(ReportKind.jam),
        BlockOutcome.noDetour,
      );
    });

    test('"Rückgängig" brings the old route back', () async {
      answers({
        3: _osrm(_viaRamp, stops: [2], ref: 'A 1'),
      });
      await drive();
      await c.reporter.reportBlock(ReportKind.jam);
      final id = c.reporter.notice!.reportId!;
      expect(c.route!.points.length, _viaRamp.length);
      await c.reporter.undo(id);
      expect(c.route!.points.length, _straight.length);
      expect(c.reports.blockedPoints, isEmpty);
      expect(c.engine!.route, same(c.route));
    });
  });

  group('routing with a stop in between', () {
    test('the stops are in the request and the stop is no arrival', () {
      final routes = RoutingService.parseOsrm(
        _osrm(_viaRamp, stops: [2]),
        TravelMode.car,
      );
      final types = routes.first.steps.map((s) => s.maneuver.type).toList();
      expect(types.where((t) => t == 'arrive').length, 1);
      expect(types.where((t) => t == 'depart').length, 1);
    });

    test('the request carries the stop and bearings for every stop', () async {
      late Uri url;
      final router = RoutingService(
        client: MockClient((r) async {
          url = r.url;
          return jsonResponse(_osrm(_viaRamp, stops: [2]));
        }),
      );
      await router.route(
        _start,
        _goal.location,
        alternatives: false,
        startBearing: 0,
        via: const [LatLng(50.008, 10.001)],
      );
      expect(url.path.split('/').last, '10.0,50.0;10.001,50.008;10.0,50.018');
      expect(url.queryParameters['bearings'], '0,60;;');
      expect(url.queryParameters['alternatives'], 'false');
    });
  });
}
