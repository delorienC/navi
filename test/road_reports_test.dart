import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/detour.dart';
import 'package:navi/logic/limit_groups.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/rerouter.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/road_reports.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));
const _metre = 1 / 111195.0;

/// An OSRM answer with the given routes, each a list of [lon, lat] points.
Map<String, dynamic> _osrm(List<List<List<double>>> routes) => {
      'code': 'Ok',
      'routes': [
        for (final pts in routes)
          {
            'distance': 2000.0,
            'duration': 143.0,
            'geometry': {'coordinates': pts},
            'legs': [
              {
                'steps': [
                  {
                    'distance': 2000,
                    'duration': 143,
                    'name': 'Weg',
                    'maneuver': {'type': 'depart', 'location': pts.first},
                  },
                  {
                    'distance': 0,
                    'duration': 0,
                    'name': 'Weg',
                    'maneuver': {'type': 'arrive', 'location': pts.last},
                  },
                ]
              }
            ],
          }
      ],
    };

const _straight = [
  [10.0, 50.0],
  [10.0, 50.009],
  [10.0, 50.018]
];

/// Goes east around the point 500 m north of the start.
const _around = [
  [10.0, 50.0],
  [10.01, 50.004],
  [10.01, 50.012],
  [10.0, 50.018]
];

RouteResult _route(List<List<double>> pts) =>
    RoutingService.parseOsrm(_osrm([pts]), TravelMode.car).first;

RoadReport _report(ReportKind kind, {String id = 'a', DateTime? at}) => RoadReport(
    id: id, kind: kind, position: const LatLng(50.003, 10.0), madeAt: at ?? DateTime(2026, 12, 21, 9), kmh: 80);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('limit values', () {
    test('10 to 130 in steps of ten, and the lifting sign last', () {
      expect(limitValues, [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130]);
      expect(allLimitValues.last, 0);
      expect(isPickableLimit(55), isFalse);
      expect(isPickableLimit(140), isFalse);
    });
  });

  group('RoadReport', () {
    test('survives saving and reading', () {
      final r = _report(ReportKind.roadworks);
      final back = RoadReport.decode(r.encode())!;
      expect(back.kind, ReportKind.roadworks);
      expect(back.kmh, 80);
      expect(back.position, r.position);
      expect(back.madeAt, r.madeAt);
    });

    test('rubbish is not a report', () {
      expect(RoadReport.decode('nope'), isNull);
      expect(RoadReport.decode('{"id":"x","k":9,"lat":1,"lon":1,"t":1}'), isNull);
    });

    test('closure and jam block, roadworks do not', () {
      expect(_report(ReportKind.closure).blocks, isTrue);
      expect(_report(ReportKind.jam).blocks, isTrue);
      expect(_report(ReportKind.roadworks).blocks, isFalse);
    });
  });

  group('RoadReports', () {
    late DateTime now;
    late int changes;
    late RoadReports reports;

    setUp(() {
      now = DateTime(2026, 12, 21, 9);
      changes = 0;
      reports = RoadReports(storage: StorageService(), now: () => now, onChange: () => changes++);
    });

    test('a roadworks ahead does not replace the open roadworks', () {
      final open = reports.add(ReportKind.roadworks, _start);
      reports.add(ReportKind.roadworks, _start, ahead: true);
      expect(reports.openRoadworks?.id, open.id);
      expect(reports.all.length, 2);
    });

    test('a report is kept on the device and read again after a restart', () async {
      reports.add(ReportKind.closure, _start);
      await Future<void>.delayed(Duration.zero);
      final again = RoadReports(storage: StorageService(), now: () => now);
      await again.load();
      expect(again.has(ReportKind.closure), isTrue);
    });

    test('a report older than an hour is not taken up again', () async {
      reports.add(ReportKind.jam, _start);
      await Future<void>.delayed(Duration.zero);
      now = now.add(const Duration(minutes: 61));
      final again = RoadReports(storage: StorageService(), now: () => now);
      await again.load();
      expect(again.all, isEmpty);
    });

    test('roadworks come back after any time, without an own limit', () async {
      reports.add(ReportKind.roadworks, _start, kmh: 60);
      await Future<void>.delayed(Duration.zero);
      now = now.add(const Duration(days: 3));
      final again = RoadReports(storage: StorageService(), now: () => now);
      await again.load();
      expect(again.ofKind(ReportKind.roadworks)!.kmh, 60);
    });

    test('lifting one report leaves the others', () {
      final a = reports.add(ReportKind.closure, _start);
      reports.add(ReportKind.jam, _start);
      expect(reports.remove(a.id), isTrue);
      expect(reports.remove(a.id), isFalse);
      expect(reports.all.single.kind, ReportKind.jam);
    });

    test('only one open roadworks at a time, ended ones stay', () {
      reports.add(ReportKind.roadworks, _start, kmh: 60);
      reports.endRoadworks(const LatLng(1, 1));
      reports.add(ReportKind.roadworks, _start, kmh: 30);
      reports.add(ReportKind.roadworks, _start, kmh: 80);
      expect(reports.all.map((r) => (r.kmh, r.open)), [(60, false), (80, true)]);
    });

    test('running roadworks change their limit and end where the driver says', () async {
      reports.add(ReportKind.roadworks, _start, kmh: 60);
      reports.setRoadworksLimit(30);
      expect(reports.openRoadworks!.kmh, 30);
      expect(reports.endRoadworks(const LatLng(1, 1)), isTrue);
      expect(reports.openRoadworks, isNull);
      expect(reports.endRoadworks(const LatLng(2, 2)), isFalse);
      await Future<void>.delayed(Duration.zero);
      final again = RoadReports(storage: StorageService(), now: () => now);
      await again.load();
      expect(again.all.single.end, const LatLng(1, 1));
    });

    test('the end of the navigation keeps roadworks and ends them there', () {
      reports.add(ReportKind.roadworks, _start, kmh: 60);
      reports.add(ReportKind.jam, _start);
      reports.clear(at: const LatLng(3, 3));
      expect(reports.all.single.kind, ReportKind.roadworks);
      expect(reports.all.single.end, const LatLng(3, 3));
    });

    test('closures and jams are points to avoid, roadworks are not', () {
      reports.add(ReportKind.roadworks, const LatLng(1, 1));
      reports.add(ReportKind.jam, const LatLng(2, 2));
      expect(reports.blockedPoints, [const LatLng(2, 2)]);
    });

    test('a passed closure is forgotten, one ahead is not', () {
      reports.add(ReportKind.closure, const LatLng(1, 1));
      reports.add(ReportKind.jam, const LatLng(2, 2));
      reports.dropPassed((p) => p.latitude == 1);
      expect(reports.all.single.kind, ReportKind.jam);
    });

    test('clear takes everything and the saved copy as well', () async {
      reports.add(ReportKind.closure, _start);
      reports.clear();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await StorageService().roadReportsRaw(), isEmpty);
    });
  });

  group('detour', () {
    final straight = _route(_straight), around = _route(_around);
    const point = LatLng(50.005, 10.0);

    test('a route through the point does not avoid it, one 700 m aside does', () {
      expect(passesNear(straight, point), isTrue);
      expect(passesNear(around, point), isFalse);
    });

    test('firstAvoiding takes the first route that keeps clear of all points', () {
      expect(firstAvoiding([straight, around], [point]), same(around));
      expect(firstAvoiding([straight], [point]), isNull);
      expect(firstAvoiding([straight, around], const []), same(straight));
    });

    test('a point that is 49 m off still counts as passed, 60 m does not', () {
      expect(passesNear(straight, LatLng(50.005, 10.0 + 49 * _metre * 1.56)), isTrue);
      expect(passesNear(straight, LatLng(50.005, 10.0 + 60 * _metre * 1.56)), isFalse);
    });

    test('the point is 250 m ahead, none close to the destination', () {
      final p = pointAhead(straight, 0)!;
      expect(distanceTo(p, _start), closeTo(250, 3));
      expect(pointAhead(straight, 1900), isNull);
    });

    test('a slice for drawing starts and ends where asked', () {
      final s = routeSlice(straight, 100, 400);
      expect(distanceTo(s.first, _start), closeTo(100, 3));
      expect(distanceTo(s.last, _start), closeTo(400, 3));
      expect(routeSlice(straight, 400, 100), isEmpty);
    });

    Future<DetourResult> ask(List<List<List<double>>> answer, {int status = 200}) {
      final router = RoutingService(
          client: MockClient((_) async =>
              status == 200 ? jsonResponse(_osrm(answer)) : http.Response('', status)));
      return findDetour(router,
          from: _start, to: _goal.location, mode: TravelMode.car, avoid: [point]);
    }

    test('the server answers with an alternative: it is taken', () async {
      final r = await ask([_straight, _around]);
      expect(r.status, DetourStatus.found);
      expect(r.route!.points.first.longitude, 10.0);
      expect(passesNear(r.route!, point), isFalse);
    });

    test('all alternatives pass the point: honestly none', () async {
      final r = await ask([_straight, _straight]);
      expect(r.status, DetourStatus.none);
      expect(r.route, isNull);
    });

    test('a server that cannot be asked: failed', () async {
      expect((await ask([_straight], status: 500)).status, DetourStatus.failed);
    });
  });

  group('rerouting after leaving the route', () {
    test('with a point to avoid the route that avoids it comes first', () async {
      final asked = <Uri>[];
      final router = RoutingService(
          client: MockClient((r) async {
        asked.add(r.url);
        return jsonResponse(_osrm([_straight, _around]));
      }));
      final r = Rerouter(router, DateTime.now);
      final answer = await r.attempt(
        from: _start,
        to: _goal.location,
        mode: TravelMode.car,
        heading: null,
        onStart: () {},
        announce: () {},
        avoid: const [LatLng(50.005, 10.0)],
      );
      expect(asked.first.queryParameters['alternatives'], 'true');
      expect(passesNear(answer.routes!.first, const LatLng(50.005, 10.0)), isFalse);
    });

    test('without points one route is asked for, as before', () async {
      final asked = <Uri>[];
      final router = RoutingService(
          client: MockClient((r) async {
        asked.add(r.url);
        return jsonResponse(_osrm([_straight]));
      }));
      await Rerouter(router, DateTime.now).attempt(
          from: _start,
          to: _goal.location,
          mode: TravelMode.car,
          heading: null,
          onStart: () {},
          announce: () {});
      expect(asked.first.queryParameters['alternatives'], 'false');
    });
  });

  group('the driver reports a closure on the way', () {
    late Future<http.Response> Function(http.Request) answer;
    late List<Uri> asked;
    late NaviController c;

    setUp(() {
      asked = [];
      answer = (_) async => jsonResponse(_osrm([_straight, _around]));
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        router: RoutingService(client: MockClient((r) {
          asked.add(r.url);
          return answer(r);
        })),
        storage: StorageService(),
        voice: TestVoice(),
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(
            client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );
    });

    tearDown(() => c.dispose());

    /// Drives north along the route up to [metres], one fix every 100 m.
    void driveTo(double metres) {
      var time = DateTime(2026);
      for (var m = 100.0; m <= metres; m += 100) {
        time = time.add(const Duration(seconds: 7));
        c.applyPosition(LatLng(50 + m * _metre, 10.0),
            speed: 14, accuracy: 5, heading: 0, time: time);
      }
    }

    Future<void> drive() async {
      answer = (_) async => jsonResponse(_osrm([_straight]));
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
      driveTo(100);
      answer = (_) async => jsonResponse(_osrm([_straight, _around]));
    }

    test('the closure is put on the route and the new route avoids it', () async {
      await drive();
      final outcome = await c.reporter.reportBlock(ReportKind.closure);
      expect(outcome, BlockOutcome.rerouted);
      final closure = c.reports.ofKind(ReportKind.closure)!;
      expect(distanceTo(closure.position, _start), closeTo(350, 5));
      expect(passesNear(c.route!, closure.position), isFalse);
      expect(c.engine!.route, same(c.route));
      expect(c.reporter.notice!.outcome, BlockOutcome.rerouted);
    });

    test('no way round: the report stays on the map, the route stays, and it says so', () async {
      await drive();
      answer = (_) async => jsonResponse(_osrm([_straight]));
      final before = c.route;
      final outcome = await c.reporter.reportBlock(ReportKind.jam);
      expect(outcome, BlockOutcome.noDetour);
      expect(c.route, same(before));
      expect(c.reports.has(ReportKind.jam), isTrue);
    });

    test('no connection: the old route stays', () async {
      await drive();
      answer = (_) async => http.Response('', 500);
      expect(await c.reporter.reportBlock(ReportKind.closure), BlockOutcome.failed);
      expect(c.reports.has(ReportKind.closure), isTrue);
    });

    test('close to the destination there is nothing to avoid', () async {
      await drive();
      driveTo(1900);
      expect(await c.reporter.reportBlock(ReportKind.closure), BlockOutcome.tooClose);
      expect(c.reports.all, isEmpty);
      expect(c.reporter.notice!.reportId, isNull);
    });

    test('a late route to the old destination does not replace the one to a car park', () async {
      await drive();
      final late = Completer<http.Response>();
      answer = (_) => late.future;
      final rerouting = c.session.reroute();
      await Future<void>.delayed(Duration.zero);
      answer = (_) async => jsonResponse(_osrm([_around]));
      const parking = Place(name: 'P', subtitle: '', location: LatLng(50.018, 10.001));
      await c.plan.redirect(parking, say: '');
      final toParking = c.engine!.route;
      late.complete(jsonResponse(_osrm([_straight])));
      await rerouting;
      expect(c.dest, same(parking));
      expect(c.engine!.route, same(toParking));
      expect(c.route, same(toParking));
    });

    test('without a navigation nothing happens', () async {
      expect(await c.reporter.reportBlock(ReportKind.closure), BlockOutcome.notNavigating);
      expect(c.reports.all, isEmpty);
    });

    test('"Rückgängig" lifts the report and asks for the route again', () async {
      await drive();
      await c.reporter.reportBlock(ReportKind.closure);
      final id = c.reporter.notice!.reportId!;
      answer = (_) async => jsonResponse(_osrm([_straight]));
      await c.reporter.undo(id);
      expect(c.reports.all, isEmpty);
      expect(c.reporter.notice, isNull);
      expect(c.route!.points.length, _straight.length);
    });

    test('the closure goes when the navigation ends', () async {
      await drive();
      await c.reporter.reportBlock(ReportKind.closure);
      c.stopNavigation();
      expect(c.reports.all, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await StorageService().roadReportsRaw(), isEmpty);
    });

    test('a closure that has been passed is forgotten', () async {
      await drive();
      c.reports.add(ReportKind.jam, LatLng(50 + 150 * _metre, 10.0));
      driveTo(200);
      expect(c.reports.has(ReportKind.jam), isTrue); // 100 m behind is not yet "passed"
      driveTo(400);
      expect(c.reports.has(ReportKind.jam), isFalse);
    });

    test('roadworks stay when the own limit goes', () async {
      await drive();
      c.limits.tapSign(60);
      c.reports.add(ReportKind.roadworks, _start, kmh: 60);
      c.limits.tapSign(60); // the same sign again: off
      expect(c.reports.has(ReportKind.roadworks), isTrue);
    });
  });
}

double distanceTo(LatLng a, LatLng b) => const Distance()(a, b);
