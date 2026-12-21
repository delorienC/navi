import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';

const _latPerMetre = 1 / 111195.0;
const _lonPerMetre = 1 / (111195.0 * 0.6428); // at 50° N

LatLng _at(double east, double north) =>
    LatLng(50 + north * _latPerMetre, 10 + east * _lonPerMetre);

/// 1 km north, U-turn, back south on the opposite lane 15 m further east.
RouteResult _thereAndBack({double backTo = 0}) {
  final points = [
    for (var n = 0.0; n <= 1000; n += 50) _at(0, n),
    for (var n = 1000.0; n >= backTo; n -= 50) _at(15, n),
  ];
  final cumulative = cumulativeDistances(points);
  RouteStep step(String type, double along, [String? modifier]) => RouteStep(
        maneuver: Maneuver(
            type: type, modifier: modifier, location: pointAlong(points, cumulative, along)),
        name: 'Ringstraße',
        distance: 0,
        duration: 0,
        alongRoute: along,
      );
  return RouteResult(
    points: points,
    cumulative: cumulative,
    distance: cumulative.last,
    duration: 150,
    mode: TravelMode.car,
    steps: [step('depart', 0), step('turn', 1000, 'uturn'), step('arrive', cumulative.last)],
  );
}

/// 3 km straight north.
RouteResult _oneWay() => _plain([_at(0, 0), _at(0, 1000), _at(0, 2000), _at(0, 3000)]);

RouteResult _plain(List<LatLng> points) {
  final cumulative = cumulativeDistances(points);
  return RouteResult(
    points: points,
    cumulative: cumulative,
    distance: cumulative.last,
    duration: 200,
    mode: TravelMode.car,
    steps: const [],
  );
}

void main() {
  for (final heading in [null, 0.0]) {
    test('one inaccurate fix does not jump to the way back (heading: $heading)', () {
      final route = _thereAndBack();
      final engine = NavigationEngine(route);
      for (var n = 0.0; n <= 700; n += 14) {
        final state =
            engine.update(_at(n == 98 ? 9 : 0, n), accuracy: 10, speed: 14, heading: heading);
        expect(state.remainingDistance, closeTo(route.lineLength - n, 20), reason: 'at $n m');
      }
    });
  }

  test('a destination on the opposite lane is not announced as reached', () {
    final said = <String>[];
    final engine = NavigationEngine(_thereAndBack(backTo: 100), onAnnounce: said.add);
    for (var n = 0.0; n <= 700; n += 14) {
      engine.update(_at(9, n), accuracy: 10, speed: 14, heading: 0);
    }
    expect(engine.arrived, isFalse);
    expect(said, isNot(contains('Du hast dein Ziel erreicht')));
  });

  group('arriving beside the goal', () {
    final t0 = DateTime(2026, 12, 21, 9);
    NavigationEngine at(List<String> said) => NavigationEngine(_oneWay(), onAnnounce: said.add);

    NavState fix(NavigationEngine e, double north, double speed, int second) =>
        e.update(_at(8, north), accuracy: 5, speed: speed, time: t0.add(Duration(seconds: second)));

    test('standing still 60 m before the goal for 10 s counts as arrived', () {
      final said = <String>[];
      final e = at(said);
      for (var n = 0.0; n <= 2940; n += 60) {
        fix(e, n, 15, (n / 15).round());
      }
      expect(e.arrived, isFalse); // moving: not yet
      expect(fix(e, 2940, 0, 200).arrived, isFalse);
      expect(fix(e, 2940, 0, 205).arrived, isFalse);
      expect(fix(e, 2940, 0, 210).arrived, isTrue);
      expect(said, contains('Du hast dein Ziel erreicht'));
    });

    test('moving again restarts the 10 seconds', () {
      final e = at([]);
      for (var n = 0.0; n <= 2940; n += 60) {
        fix(e, n, 15, (n / 15).round());
      }
      fix(e, 2940, 0, 200);
      fix(e, 2945, 4, 206); // rolls on
      expect(fix(e, 2945, 0, 212).arrived, isFalse);
      expect(fix(e, 2945, 0, 222).arrived, isTrue);
    });

    test('standing still 150 m away is not arrived', () {
      final e = at([]);
      for (var n = 0.0; n <= 2850; n += 60) {
        fix(e, n, 15, (n / 15).round());
      }
      fix(e, 2850, 0, 200);
      expect(fix(e, 2850, 0, 260).arrived, isFalse);
    });
  });

  test('the whole route including the U-turn still ends at the destination', () {
    final route = _thereAndBack();
    final engine = NavigationEngine(route);
    for (var m = 0.0; m <= route.lineLength; m += 14) {
      final here = pointAlong(route.points, route.cumulative, m);
      final state = engine.update(here, accuracy: 5, speed: 14, heading: m < 1000 ? 0 : 180);
      expect(state.offRoute, isFalse, reason: 'at $m m');
    }
    expect(engine.arrived, isTrue);
  });

  test('a shortcut is accepted after three matching fixes, without rerouting', () {
    final engine = NavigationEngine(
        _plain([_at(0, 0), _at(0, 500), _at(500, 500), _at(500, 0), _at(1500, 0)]));
    engine.update(_at(0, 0), accuracy: 5, speed: 10);
    final remaining = [
      for (final east in [800.0, 810.0, 820.0])
        engine.update(_at(east, 0), accuracy: 5, speed: 10, heading: 90).remainingDistance,
    ];
    expect(remaining[1], greaterThan(2000));
    expect(remaining[2], closeTo(680, 5));
    expect(engine.needsReroute, isFalse);
  });

  test('after a tunnel without GPS the position catches up at once', () {
    final engine = NavigationEngine(_oneWay());
    final start = DateTime(2026);
    engine.update(_at(0, 100), speed: 20, heading: 0, time: start);
    final state = engine.update(_at(0, 1300),
        speed: 20, heading: 0, time: start.add(const Duration(seconds: 60)));
    expect(state.remainingDistance, closeTo(1700, 5));
  });

  test('driving back the way one came triggers a new route', () {
    final engine = NavigationEngine(_oneWay());
    for (var n = 0.0; n <= 500; n += 14) {
      engine.update(_at(0, n), accuracy: 5, speed: 14, heading: 0);
    }
    for (var n = 490.0; n >= 200 && !engine.needsReroute; n -= 14) {
      engine.update(_at(0, n), accuracy: 5, speed: 14, heading: 180);
    }
    expect(engine.needsReroute, isTrue);
  });

  test('angle between bearings wraps around north', () {
    expect(angleBetween(350, 10), 20);
    expect(angleBetween(0, 180), 180);
  });
}
