import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/accident_jam.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/traffic_events.dart';
import 'package:navi/traffic_models.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres) => LatLng(50 + metres * _m, 10);

/// A report of the warning list in the form the Autobahn API gives it.
Map<String, Object?> _warning(
  String id,
  List<String> lines, {
  String? abnormal,
  double from = 1000,
  double to = 2000,
}) => {
  'identifier': id,
  'isBlocked': 'false',
  'future': false,
  'title': 'A8 | Test',
  'subtitle': ' Karlsruhe -> München',
  'abnormalTrafficType': ?abnormal,
  'coordinate': {'lat': _at(from).latitude, 'long': 10.0},
  'description': ['Beginn: 22.12.26 um 09:00 Uhr', '', 'Zusammengesetzte Verkehrsinformation', '', ...lines],
  'geometry': {
    'type': 'LineString',
    'coordinates': [
      for (var m = from; m <= to; m += 100) [10.0, _at(m).latitude],
    ],
  },
};

List<TrafficEvent> _parse(List<Map<String, Object?>> items) =>
    parseTrafficFeed(jsonEncode({'warning': items}), TrafficFeed.warning, 'A8');

// The forms seen live on 2026-12-22.
const _accidentAlone = ['Unfall, seit 22.12.2026, 08:06', 'Ereignismeldung:', '- Unfall'];
const _accidentJam = [
  'Ereignismeldung:',
  '- Unfall mit mehreren Fahrzeugen',
  '- Fahrstreifen blockiert',
  '- Reisezeitverlust: 16 Minuten',
];
const _jamAlone = ['Angespannte Verkehrslage, seit 21.12.2026, 07:55', 'Ereignismeldung:', '- Im Stillstand'];

RouteResult _route() {
  final points = [_at(0), _at(6000)];
  final cumulative = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: cumulative.last,
    duration: 300,
    mode: TravelMode.car,
    cumulative: cumulative,
  );
}

void main() {
  group('reading an accident', () {
    test('"- Unfall" under Ereignismeldung is an accident, with or without a jam type', () {
      final e = _parse([
        _warning('a', _accidentAlone),
        _warning('b', _accidentJam, abnormal: 'UNSPECIFIED_ABNORMAL_TRAFFIC'),
      ]);
      expect(e.map((x) => x.accident), [true, true]);
      expect(e[0].kind, TrafficKind.accident);
      expect(e[1].kind, TrafficKind.jam);
    });

    test('a jam without the word is no accident', () {
      final e = _parse([_warning('j', _jamAlone, abnormal: 'QUEUING_TRAFFIC')]);
      expect(e.single.accident, isFalse);
      expect(e.single.kind, TrafficKind.jam);
    });

    test('negations, follow-up words and an ended accident do not count', () {
      expect(namesAccident('Ereignismeldung:\n- kein Unfall'), isFalse);
      expect(namesAccident('Ereignismeldung:\n- Unfallstelle wird geräumt'), isFalse);
      expect(namesAccident('Ereignismeldung:\n- Unfallaufnahme'), isFalse);
      expect(namesAccident('Ereignismeldung:\n- Unfall beseitigt'), isFalse);
      expect(namesAccident('Der Verkehr staut sich nach einem Unfall zurück'), isFalse);
      expect(namesAccident('Ereignismeldung:\n- Unfall'), isTrue);
    });

    test('only the warning list can name an accident', () {
      final body = jsonEncode({
        'roadworks': [_warning('r', _accidentAlone)],
      });
      expect(parseTrafficFeed(body, TrafficFeed.roadworks, 'A8').single.accident, isFalse);
    });
  });

  group('accident with a jam on the route', () {
    List<RouteTrafficEvent> onRoute(List<Map<String, Object?>> items) => reportsOnRoute(_parse(items), _route());

    test('one report with both is a jam with an accident', () {
      final found = accidentJams(onRoute([_warning('x', _accidentJam, abnormal: 'UNSPECIFIED_ABNORMAL_TRAFFIC')]));
      expect(found.single.hasJam, isTrue);
      expect(found.single.alongStart, closeTo(1000, 120));
      expect(found.single.alongEnd, closeTo(2000, 120));
    });

    test('an accident and a jam that overlap belong together', () {
      final found = accidentJams(
        onRoute([
          _warning('acc', _accidentAlone, from: 1800, to: 1900),
          _warning('jam', _jamAlone, abnormal: 'QUEUING_TRAFFIC', from: 1000, to: 2000),
        ]),
      );
      expect(found.single.key, 'acc');
      expect(found.single.jam!.event.id, 'jam');
      expect(found.single.alongStart, closeTo(1000, 120));
    });

    test('an accident right behind the jam belongs to it, one far away does not', () {
      final near = accidentJams(
        onRoute([
          _warning('acc', _accidentAlone, from: 2200, to: 2300),
          _warning('jam', _jamAlone, abnormal: 'QUEUING_TRAFFIC', from: 1000, to: 2000),
        ]),
      );
      expect(near.single.hasJam, isTrue);
      final far = accidentJams(
        onRoute([
          _warning('acc', _accidentAlone, from: 4000, to: 4100),
          _warning('jam', _jamAlone, abnormal: 'QUEUING_TRAFFIC', from: 1000, to: 2000),
        ]),
      );
      expect(far.single.hasJam, isFalse);
    });

    test('an accident alone has no jam; a jam alone is no accident', () {
      final alone = accidentJams(onRoute([_warning('acc', _accidentAlone)]));
      expect(alone.single.hasJam, isFalse);
      expect(accidentJams(onRoute([_warning('j', _jamAlone, abnormal: 'QUEUING_TRAFFIC')])), isEmpty);
    });

    test('the other carriageway is not on the route and is left out', () {
      final back = _warning('back', _accidentAlone);
      back['geometry'] = {
        'type': 'LineString',
        'coordinates': [
          for (var m = 2000.0; m >= 1000; m -= 100) [10.0, _at(m).latitude],
        ],
      };
      expect(accidentJams(onRoute([back])), isEmpty);
    });
  });
}
