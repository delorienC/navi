import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/traffic_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/traffic_events.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/traffic_models.dart';
import 'package:navi/widgets/navi_map.dart';

final _points = [const LatLng(50, 10), const LatLng(50.2, 10)];
final _route = RouteResult(
  points: _points,
  distance: 22000,
  duration: 800,
  mode: TravelMode.car,
  cumulative: cumulativeDistances(_points),
  steps: [
    RouteStep(
      maneuver: Maneuver(type: 'depart', location: _points.first),
      name: '',
      ref: 'A 3',
      distance: 22000,
      duration: 800,
    ),
  ],
);

Map<String, Object?> _warning(String id, {String? type, List<String> text = const []}) => {
  'identifier': id,
  'subtitle': 'Köln -> Frankfurt',
  'abnormalTrafficType': ?type,
  'coordinate': {'lat': 50.1, 'long': 10},
  'description': text,
  'geometry': {
    'type': 'LineString',
    'coordinates': [
      [10, 50.1],
      [10, 50.12],
    ],
  },
};

void main() {
  TrafficEvent parse(Map<String, Object?> w) => parseTrafficFeed(
    jsonEncode({
      'warning': [w],
    }),
    TrafficFeed.warning,
    'A3',
  ).single;

  test('road damage and a closed lane are no jam; the cause is kept', () {
    final damage = parse(_warning('x', text: ['Ereignismeldung:', '- Fahrbahnschäden']));
    expect(damage.kind, TrafficKind.hazard);
    expect(damage.cause, 'Fahrbahnschäden');
    final works = parse(
      _warning(
        'x',
        type: 'UNSPECIFIED_ABNORMAL_TRAFFIC',
        text: ['Ereignismeldung:', '- Fahrstreifen gesperrt', '- langsam fahrende Arbeitsfahrzeuge'],
      ),
    );
    expect(works.kind, TrafficKind.hazard);
    expect(parse(_warning('x', type: 'QUEUING_TRAFFIC')).kind, TrafficKind.jam);
    expect(
      parse(_warning('x', type: 'UNSPECIFIED_ABNORMAL_TRAFFIC', text: ['- Reisezeitverlust: 5 Minuten'])).kind,
      TrafficKind.jam,
    );
  });

  void run(void Function(FakeAsync async, TrafficWatch watch, void Function(String? id) answer, List<int> asked) body) {
    fakeAsync((async) {
      String? id = 'INRIX--1';
      final asked = <int>[];
      final client = MockClient((r) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final feed = r.url.pathSegments.last;
        if (feed == 'warning') asked.add(async.elapsed.inMinutes);
        if (id == null) return http.Response('', 500);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              feed: [if (feed == 'warning' && id != '') _warning(id!, type: 'QUEUING_TRAFFIC')],
            }),
          ),
          200,
        );
      });
      DateTime now() => DateTime(2026, 12, 24, 17).add(async.elapsed);
      final watch = TrafficWatch(
        TrafficService(client: client, now: now),
        () {},
        now: now,
      );
      watch.load(_route, keepRefreshing: true);
      async.elapse(const Duration(seconds: 5));
      body(async, watch, (v) => id = v, asked);
      watch.clear();
    });
  }

  test('every three minutes the data really come anew, and a jam that ended goes', () {
    run((async, watch, answer, asked) {
      expect(watch.ahead(0), hasLength(1));
      answer('');
      async.elapse(const Duration(minutes: 3));
      expect(asked, [0, 3]);
      expect(watch.ahead(0), isEmpty);
    });
  });

  test('closed once, a jam stays closed though its id changes', () {
    run((async, watch, answer, asked) {
      watch.dismiss(watch.ahead(0).single.event.id);
      answer('INRIX--2');
      async.elapse(const Duration(minutes: 3));
      expect(asked, hasLength(2));
      expect(watch.ahead(0), isEmpty);
      expect(watch.ahead(0, withDismissed: true), hasLength(1));
    });
  });

  test('without network a jam is marked old after 15 minutes and gone after 30', () {
    run((async, watch, answer, asked) {
      answer(null);
      async.elapse(const Duration(minutes: 13));
      expect(watch.oldSince(watch.ahead(0).single), isNull);
      async.elapse(const Duration(minutes: 3));
      expect(watch.oldSince(watch.ahead(0).single)!.hour, 17);
      async.elapse(const Duration(minutes: 15));
      expect(watch.ahead(0), isEmpty);
      answer('INRIX--3');
      async.elapse(const Duration(minutes: 7));
      expect(watch.ahead(0), hasLength(1), reason: 'back soon after the network is');
    });
  });

  test('a mere warning is drawn below a jam', () {
    RouteTrafficEvent on(TrafficKind kind) => RouteTrafficEvent(
      event: TrafficEvent(
        id: kind.name,
        road: 'A3',
        kind: kind,
        title: '',
        subtitle: '',
        description: '',
        position: _points.first,
        geometry: [_points.first],
        blocked: false,
        future: false,
      ),
      alongStart: 0,
      alongEnd: 1,
      offset: 0,
      blocksRoute: false,
    );
    expect(trafficMarks([on(TrafficKind.jam), on(TrafficKind.hazard)]).map((e) => e.event.kind), [
      TrafficKind.hazard,
      TrafficKind.jam,
    ]);
  });
}
