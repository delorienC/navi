import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/api_config.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/traffic_events.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/traffic_models.dart';

http.Response reply(String body, [int status = 200]) => http.Response.bytes(
  utf8.encode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

String fixture(String name) =>
    File('test/fixtures/$name.json').readAsStringSync();

List<TrafficEvent> parse(String name, TrafficFeed feed, String road) =>
    parseTrafficFeed(fixture(name), feed, road);

LatLng coord(List<dynamic> c) =>
    LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());

/// Geometry of the [index]th report of a fixture list.
List<LatLng> geometryOf(String name, String feed, int index) {
  final list = (jsonDecode(fixture(name)) as Map)[feed] as List;
  return [
    for (final c in list[index]['geometry']['coordinates'] as List)
      coord(c as List),
  ];
}

RouteResult routeOn(List<LatLng> points, {List<String> refs = const ['A 8']}) {
  final cumulative = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: [
      for (final ref in refs)
        RouteStep(
          maneuver: Maneuver(type: 'depart', location: points.first),
          name: '',
          ref: ref,
          distance: cumulative.last,
          duration: 60,
        ),
    ],
    distance: cumulative.last,
    duration: 60,
    mode: TravelMode.car,
    cumulative: cumulative,
  );
}

LatLng north(LatLng p, double meters) =>
    LatLng(p.latitude + meters / 111195, p.longitude);

void main() {
  group('road references', () {
    test('motorway numbers are found and written without a space', () {
      expect(motorwayRefs('A 66'), ['A66']);
      expect(motorwayRefs('A 66 / A 5'), ['A66', 'A5']);
      expect(motorwayRefs('E 35 / A 648'), ['A648']);
      expect(motorwayRefs('A8'), ['A8']);
    });

    test('federal and state roads are not motorways', () {
      expect(motorwayRefs('B 27'), isEmpty);
      expect(motorwayRefs('L 1176'), isEmpty);
      expect(motorwayRefs('BAB 8'), isEmpty);
      expect(motorwayRefs(null), isEmpty);
    });

    test('the roads of a route are sorted by length and capped', () {
      final pts = [const LatLng(50, 8), const LatLng(50.1, 8)];
      final route = routeOn(
        pts,
        refs: ['A 1', 'A 2 / A 3', 'A 4', 'A 5', 'A 6', 'A 7', 'A 8'],
      );
      expect(motorwaysOnRoute(route).length, trafficMaxRoads);
      expect(motorwaysOnRoute(route, max: 2), ['A1', 'A2']);
    });
  });

  group('parser with real answers', () {
    test('the list of an empty road is empty', () {
      expect(
        parse('autobahn_a66_warning', TrafficFeed.warning, 'A66'),
        isEmpty,
      );
    });

    test('roadworks are read with position, stretch and time', () {
      final events = parse(
        'autobahn_a66_roadworks',
        TrafficFeed.roadworks,
        'A66',
      );
      expect(events, hasLength(9));
      final first = events.first;
      expect(first.kind, TrafficKind.roadworks);
      expect(first.road, 'A66');
      expect(first.title, 'A66 | Hanauer Kreuz - Langenselbolder Dreieck');
      expect(first.subtitle, 'Aschaffenburg -> Gießen');
      expect(first.position.latitude, closeTo(50.1454, 1e-3));
      expect(first.geometry.length, greaterThan(2));
      expect(first.description, contains('Verkehrszeichenbrücke'));
      expect(first.blocked, isFalse);
      expect(events[1].start, DateTime.parse('2026-06-15T15:30:00+02:00'));
    });

    test('closures are read as closures', () {
      final events = parse('autobahn_a66_closure', TrafficFeed.closure, 'A66');
      expect(events.map((e) => e.kind).toSet(), {TrafficKind.closure});
      expect(events, hasLength(2));
    });

    test('a jam is told from other warnings, with the delay', () {
      final events = parse('autobahn_a3_warning', TrafficFeed.warning, 'A3');
      expect(events.map((e) => e.kind), [
        TrafficKind.jam,
        TrafficKind.jam,
        TrafficKind.hazard,
        TrafficKind.hazard,
      ]);
      expect(events.first.delayMinutes, 12);
      expect(events.last.delayMinutes, isNull);
    });

    test('a warning of a road works without a title or geometry', () {
      final body = jsonEncode({
        'warning': [
          {
            'coordinate': {'lat': 50.0, 'long': 8.0},
            'description': 'Stau auf der Strecke',
          },
        ],
      });
      final e = parseTrafficFeed(body, TrafficFeed.warning, 'A5').single;
      expect(e.kind, TrafficKind.jam);
      expect(e.title, 'A5');
      expect(e.geometry, [const LatLng(50, 8)]);
    });

    test('broken or foreign answers are refused', () {
      expect(
        () => parseTrafficFeed('<html>', TrafficFeed.warning, 'A8'),
        throwsFormatException,
      );
      expect(
        () => parseTrafficFeed('{"roadworks": []}', TrafficFeed.warning, 'A8'),
        throwsFormatException,
      );
      expect(
        () => parseTrafficFeed('[]', TrafficFeed.warning, 'A8'),
        throwsFormatException,
      );
    });
  });

  group('reports near the route', () {
    final a8 = parse('autobahn_a8_warning', TrafficFeed.warning, 'A8');
    final eastbound = geometryOf('autobahn_a8_warning', 'warning', 0);

    test(
      'a route along the report finds it, with the second one inside it',
      () {
        final found = reportsOnRoute(a8, routeOn(eastbound));
        expect(found.map((e) => e.event.id), [a8[0].id, a8[1].id]);
        expect(found.first.alongStart, lessThan(50));
        expect(found.first.offset, lessThan(trafficMaxOffset));
        expect(found.last.alongStart, greaterThan(found.first.alongStart));
      },
    );

    test('the other carriageway is not meant', () {
      final found = reportsOnRoute(a8, routeOn(eastbound.reversed.toList()));
      expect(found.map((e) => e.event.id), [
        a8[2].id,
      ], reason: 'only the westbound report');
    });

    test(
      'a route in the other direction finds the report of that direction',
      () {
        final westbound = geometryOf('autobahn_a8_warning', 'warning', 2);
        final found = reportsOnRoute(a8, routeOn(westbound));
        expect(found.single.event.id, a8[2].id);
        // A lane closed for work vehicles, no jam and no lost time named.
        expect(found.single.event.kind, TrafficKind.hazard);
      },
    );

    test(
      'a route 400 m beside the report does not find it, 100 m beside it does',
      () {
        expect(
          reportsOnRoute(
            a8,
            routeOn(eastbound.map((p) => north(p, 400)).toList()),
          ),
          isEmpty,
        );
        expect(
          reportsOnRoute(
            a8,
            routeOn(eastbound.map((p) => north(p, 100)).toList()),
          ),
          isNotEmpty,
        );
      },
    );

    test('reports for later are dropped', () {
      final body = jsonDecode(fixture('autobahn_a8_warning')) as Map;
      for (final w in body['warning'] as List) {
        (w as Map)['future'] = true;
      }
      final later = parseTrafficFeed(
        jsonEncode(body),
        TrafficFeed.warning,
        'A8',
      );
      expect(reportsOnRoute(later, routeOn(eastbound)), isEmpty);
    });

    test('a closure on the route blocks it, roadworks do not', () {
      final closures = parse(
        'autobahn_a66_closure',
        TrafficFeed.closure,
        'A66',
      );
      final ramp = geometryOf('autobahn_a66_closure', 'closure', 0);
      final route = routeOn(
        [north(ramp.first, -30), ...ramp, north(ramp.last, 30)],
        refs: ['A 66'],
      );
      final found = reportsOnRoute(closures, route);
      expect(found.first.blocksRoute, isTrue);

      final works = parse(
        'autobahn_a66_roadworks',
        TrafficFeed.roadworks,
        'A66',
      );
      final onWorks = reportsOnRoute(
        works,
        routeOn(geometryOf('autobahn_a66_roadworks', 'roadworks', 0)),
      );
      expect(onWorks.first.blocksRoute, isFalse);
    });

    test('a closure that only touches the route end does not block it', () {
      final closures = parse(
        'autobahn_a66_closure',
        TrafficFeed.closure,
        'A66',
      );
      final g = closures.first.geometry;
      final route = routeOn([north(g.first, -500), g.first]);
      final found = reportsOnRoute(closures, route);
      expect(found.every((e) => !e.blocksRoute), isTrue);
    });

    test('results are sorted along the route', () {
      final all = [...a8.reversed];
      final found = reportsOnRoute(all, routeOn(eastbound));
      expect(
        found.map((e) => e.alongStart).toList(),
        orderedEquals([...found.map((e) => e.alongStart)]..sort()),
      );
    });
  });

  group('service', () {
    final eastbound = geometryOf('autobahn_a8_warning', 'warning', 0);
    late List<http.Request> asked;
    late DateTime now;

    String answer(Uri url) {
      final feed = url.pathSegments.last;
      return feed == 'warning'
          ? fixture('autobahn_a8_warning')
          : '{"$feed":[]}';
    }

    TrafficService service(
      Future<http.Response> Function(http.Request) handler, {
      Duration timeout = const Duration(seconds: 10),
      int parallel = 3,
    }) => TrafficService(
      client: MockClient((r) {
        asked.add(r);
        return handler(r);
      }),
      now: () => now,
      timeout: timeout,
      maxParallel: parallel,
    );

    Future<http.Response> ok(http.Request r) async => reply(answer(r.url));

    setUp(() {
      asked = [];
      now = DateTime(2026, 12, 21, 9);
    });

    test(
      'asks the three lists of each motorway with the app user agent',
      () async {
        final report = await service(ok).reportFor(routeOn(eastbound));
        expect(
          asked.map((r) => r.url.toString()),
          unorderedEquals([
            'https://verkehr.autobahn.de/o/autobahn/A8/services/warning',
            'https://verkehr.autobahn.de/o/autobahn/A8/services/roadworks',
            'https://verkehr.autobahn.de/o/autobahn/A8/services/closure',
          ]),
        );
        expect(
          asked.every((r) => r.headers['User-Agent'] == ApiConfig.userAgent),
          isTrue,
        );
        expect(report.roads, ['A8']);
        expect(report.events, hasLength(2));
        expect(report.hasError, isFalse);
        expect(report.updated, now);
      },
    );

    test('a route without motorway asks nothing', () async {
      final report = await service(ok)
          .reportFor(routeOn(eastbound, refs: ['B 12']));
      expect(asked, isEmpty);
      expect(report.events, isEmpty);
      expect(report.hasError, isFalse);
    });

    test('answers within two minutes come from the cache', () async {
      final s = service(ok);
      await s.reportFor(routeOn(eastbound));
      now = now.add(const Duration(seconds: 100));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(3));
      now = now.add(const Duration(seconds: 30));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(6));
    });

    test('simultaneous calls share one request per list', () async {
      final s = service(ok);
      await Future.wait([
        s.reportFor(routeOn(eastbound)),
        s.reportFor(routeOn(eastbound)),
      ]);
      expect(asked, hasLength(3));
    });

    test('at most the allowed number of requests run at once', () async {
      var running = 0, most = 0;
      final s = service((r) async {
        most = ++running > most ? running : most;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        running--;
        return reply(answer(r.url));
      }, parallel: 2);
      final report = await s.reportFor(
        routeOn(eastbound, refs: ['A 8', 'A 9', 'A 10']),
      );
      expect(asked, hasLength(9));
      expect(most, 2);
      expect(report.hasError, isFalse);
    });

    test('a server error gives an empty list and names the road', () async {
      final report = await service((r) async => http.Response('boom', 500))
          .reportFor(routeOn(eastbound));
      expect(report.events, isEmpty);
      expect(report.failedRoads, ['A8']);
      expect(report.hasError, isTrue);
      expect(report.updated, isNull);
    });

    test('broken JSON is an error, not an empty list', () async {
      final report = await service(
        (r) async => http.Response('{"warning": ', 200),
      ).reportFor(routeOn(eastbound));
      expect(report.failedRoads, ['A8']);
    });

    test('a request that takes too long is an error', () async {
      final never = Completer<http.Response>();
      final report = await service(
        (r) => never.future,
        timeout: const Duration(milliseconds: 30),
      ).reportFor(routeOn(eastbound));
      expect(report.failedRoads, ['A8']);
    });

    test('no connection is an error', () async {
      final report = await service(
        (r) async => throw const SocketException('offline'),
      ).reportFor(routeOn(eastbound));
      expect(report.failedRoads, ['A8']);
    });

    test('after an error the service waits, with growing pauses', () async {
      final s = service((r) async => http.Response('boom', 503));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(3));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(3), reason: 'still in the first pause');
      now = now.add(const Duration(seconds: 31));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(6));
      now = now.add(const Duration(seconds: 31));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(6), reason: 'second pause is 60 s');
      now = now.add(const Duration(seconds: 30));
      await s.reportFor(routeOn(eastbound));
      expect(asked, hasLength(9));
    });

    test(
      'old data stays visible when a refresh fails, and the error is named',
      () async {
        var fail = false;
        final s = service(
          (r) async => fail ? http.Response('boom', 500) : reply(answer(r.url)),
        );
        await s.reportFor(routeOn(eastbound));
        fail = true;
        now = now.add(const Duration(minutes: 6));
        final report = await s.reportFor(routeOn(eastbound));
        expect(report.events, hasLength(2));
        expect(report.failedRoads, ['A8']);
        expect(report.updated, DateTime(2026, 12, 21, 9));
      },
    );

    test('a success after an error clears the error', () async {
      var fail = true;
      final s = service(
        (r) async => fail ? http.Response('boom', 500) : reply(answer(r.url)),
      );
      await s.reportFor(routeOn(eastbound));
      fail = false;
      now = now.add(const Duration(seconds: 31));
      final report = await s.reportFor(routeOn(eastbound));
      expect(report.hasError, isFalse);
      expect(report.events, hasLength(2));
    });

    test('the blocking report is found and the source line is fixed', () async {
      final ramp = geometryOf('autobahn_a66_closure', 'closure', 0);
      final route = routeOn(
        [north(ramp.first, -30), ...ramp, north(ramp.last, 30)],
        refs: ['A 66'],
      );
      final report = await service(
        (r) async => reply(
          r.url.pathSegments.last == 'closure'
              ? fixture('autobahn_a66_closure')
              : '{"${r.url.pathSegments.last}":[]}',
        ),
      ).reportFor(route);
      expect(report.firstBlocking, isNotNull);
      expect(const TrafficReport().firstBlocking, isNull);
      expect(trafficAttribution, 'Verkehrsdaten: Die Autobahn GmbH des Bundes');
    });
  });
}
