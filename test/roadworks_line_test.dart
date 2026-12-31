import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/works_line.dart';
import 'package:navi/logic/works_stretch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/routing_service.dart';

const _metre = 1 / 111195.0;

/// A 2 km route straight north from (50.0, 10.0).
RouteResult _north() => RoutingService.parseOsrm({
  'code': 'Ok',
  'routes': [
    {
      'distance': 2000.0,
      'duration': 143.0,
      'geometry': {
        'coordinates': [
          [10.0, 50.0],
          [10.0, 50.009],
          [10.0, 50.018],
        ],
      },
      'legs': [
        {'steps': []},
      ],
    },
  ],
}, TravelMode.car).first;

RoadReport _works(LatLng at, {LatLng? end, List<LatLng> way = const [], int? kmh = 60}) => RoadReport(
  id: 'w',
  kind: ReportKind.roadworks,
  position: at,
  madeAt: DateTime(2026, 12, 21, 9),
  kmh: kmh,
  end: end,
  bearing: 0,
  way: way,
);
LatLng _at(double m, {double east = 0}) => LatLng(50.0 + m * _metre, 10.0 + east * _metre / 0.6428);

void main() {
  const onRoute = LatLng(50.0 + 500 * _metre, 10.0);
  const laterOnRoute = LatLng(50.0 + 900 * _metre, 10.0);
  const farAway = LatLng(50.2, 8.6);

  test('ended roadworks on the route follow the route', () {
    final line = roadworksLine(_works(onRoute, end: laterOnRoute), _north());
    expect(line.length, greaterThanOrEqualTo(2));
    expect(const Distance()(line.first, onRoute), closeTo(0, 3));
    expect(const Distance()(line.last, laterOnRoute), closeTo(0, 3));
  });

  test('ended roadworks off the route draw no straight line across the map', () {
    expect(roadworksLine(_works(farAway, end: onRoute), _north()), isEmpty);
    expect(roadworksLine(_works(onRoute, end: farAway), _north()), isEmpty);
  });

  test('ended roadworks without a route draw no line, only the sign', () {
    expect(roadworksLine(_works(onRoute, end: laterOnRoute), null), isEmpty);
  });

  test('roadworks whose end is not known go as far as the car has driven', () {
    expect(roadworksLine(_works(onRoute), _north()), isEmpty);
    final line = roadworksLine(_works(onRoute), _north(), driven: [onRoute, _at(650), _at(800)]);
    expect(const Distance()(line.first, onRoute), closeTo(0, 3));
    expect(const Distance()(line.last, _at(800)), closeTo(0, 3));
    final free = roadworksLine(_works(onRoute), null, driven: [onRoute, _at(650), _at(800)]);
    expect(free, hasLength(3), reason: 'without a route, too');
  });

  test('open roadworks that were driven before are drawn to their known end', () {
    final line = roadworksLine(_works(onRoute, way: [onRoute, laterOnRoute]), _north(), driven: [onRoute, _at(600)]);
    expect(const Distance()(line.last, laterOnRoute), closeTo(0, 3));
  });

  group('the time through roadworks', () {
    final works = _works(onRoute, end: _at(1500), way: [onRoute, _at(1000), _at(1500)], kmh: 30);
    // 2 km in 143 s are 14 m/s; at 30 the car drives 7.5 m/s.
    const longer = 1000 / 7.5 - 1000 / 13.99;

    test('is added for the metres in them', () {
      expect(worksDelay([works], _north()), closeTo(longer, 1));
      final inThem = works.copyWith(position: _at(-500), way: [_at(-500), _at(500)]);
      expect(worksDelay([inThem], _north()), closeTo(longer / 2, 1), reason: 'the route begins in the middle');
    });

    test('is not guessed: not without a limit, an end that was seen, or on another way', () {
      final unknown = {
        'no limit': _works(onRoute, end: _at(1500), way: works.way, kmh: null),
        'no slower': _works(onRoute, end: _at(1500), way: works.way, kmh: 100),
        'end not seen': _works(onRoute, end: _at(1500), kmh: 30),
        'other side': _works(_at(1500), end: onRoute, way: [_at(1500), onRoute], kmh: 30),
        'beside': _works(_at(500, east: 90), way: [_at(500, east: 90), _at(1500, east: 90)], kmh: 30),
      };
      for (final e in unknown.entries) {
        expect(worksDelay([e.value], _north()), 0, reason: e.key);
      }
    });
  });

  group('the way through roadworks', () {
    late WorksStretch s;
    final r = _works(_at(0));
    setUp(() => s = WorksStretch()..begin(r));
    bool to(double from, double to, {double east = 0}) {
      var over = false;
      for (var m = from; m <= to; m += 20) {
        over = s.drive(r, _at(m, east: east), 20, null) || over;
      }
      return over;
    }

    test('grows with the drive, from the mark on', () {
      to(-60, 400); // the mark lay 60 m ahead
      expect(lineLength(s.upTo(r, _at(400))), closeTo(400, 2));
      expect(s.upTo(r, _at(400)).first, r.position);
    });

    test('is over where their sign said', () {
      s.lasts(300);
      expect(to(0, 280), isFalse);
      expect(to(300, 300), isTrue);
    });

    test('is not known after a gap, after a turn, or for others', () {
      to(0, 200);
      expect(s.upTo(r, _at(200)), isNotEmpty);
      s.drive(r, _at(1600), 20, null);
      to(1620, 1700);
      expect(s.upTo(r, _at(1700)), isEmpty);
      s.begin(r);
      to(0, 200);
      for (var e = 10.0; e <= 120; e += 10) {
        s.drive(r, _at(200, east: e), 8, null);
      }
      expect(s.upTo(r, _at(200, east: 120)), isEmpty);
    });
  });

  test('the way is saved with them; moved or left, nothing wrong stays', () {
    final w = _works(onRoute, end: laterOnRoute, way: [onRoute, laterOnRoute]);
    final again = RoadReport.decode(w.encode())!;
    expect(again.way, hasLength(2));
    expect(const Distance()(again.way.last, laterOnRoute), lessThan(2));
    expect(w.copyWith(again: true).open, isTrue);
    expect(w.copyWith(again: true).left().end, laterOnRoute);
    expect(_works(onRoute).left().end, onRoute);
  });
}
