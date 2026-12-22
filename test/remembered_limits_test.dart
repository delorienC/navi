import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/remembered_limits.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres, {double east = 0}) => LatLng(50 + metres * _m, 10 + east * _m * 1.556);

OwnTrail _trail(LatLng? from, LatLng? to, {int sign = 50, List<LatLng> path = const []}) => OwnTrail(
    path: path,
    sign: sign,
    kmh: sign,
    roadClass: RoadClass.urban,
    from: from,
    to: to,
    startedAt: DateTime(2026, 12, 20),
    endedAt: DateTime(2026, 12, 20));

void main() {
  final points = [_at(0), _at(2000)];
  final cumulative = cumulativeDistances(points);

  test('a stretch on the route in the driving direction is found', () {
    final found = rememberedStretches(points, cumulative, [_trail(_at(500), _at(900))]);
    expect(found.single.start, closeTo(500, 1));
    expect(found.single.end, closeTo(900, 1));
    expect(found.single.contains(700), isTrue);
    expect(found.single.contains(950), isFalse);
  });

  test('the same road the other way round does not count', () {
    expect(rememberedStretches(points, cumulative, [_trail(_at(900), _at(500))]), isEmpty);
  });

  test('a stretch on another road does not count', () {
    expect(rememberedStretches(points, cumulative, [_trail(_at(500, east: 200), _at(900, east: 200))]),
        isEmpty);
  });

  test('a stretch without its start is left out', () {
    expect(rememberedStretches(points, cumulative, [_trail(null, _at(900))]), isEmpty);
  });

  test('the newest stretch comes first', () {
    final found = rememberedStretches(
        points, cumulative, [_trail(_at(500), _at(900), sign: 30), _trail(_at(510), _at(890))]);
    expect(found.map((s) => s.trail.sign), [50, 30]);
  });

  test('stretches with ends within 30 m are the same', () {
    expect(sameStretch(_trail(_at(500), _at(900)), _trail(_at(520), _at(880))), isTrue);
    expect(sameStretch(_trail(_at(500), _at(900)), _trail(_at(500), _at(1000))), isFalse);
  });

  group('with the driven path', () {
    // Driven north from 500 m to 1500 m, a point every 100 m.
    final path = [for (var m = 500.0; m <= 1500; m += 100) _at(m)];
    final old = _trail(_at(500), _at(1500), path: path);

    test('a route that turns off before the end keeps the limit up to the turn', () {
      // New route: same road to 900 m, then east.
      final turn = [_at(0), _at(900), _at(900, east: 1000)];
      final found = rememberedStretches(turn, cumulativeDistances(turn), [old]);
      expect(found.single.start, closeTo(500, 1));
      expect(found.single.end, closeTo(900, 30));
      expect(found.single.contains(800), isTrue);
      expect(found.single.contains(1000), isFalse);
    });

    test('a route along the whole path keeps the limit to the saved end', () {
      final found = rememberedStretches(points, cumulative, [old]);
      expect(found.single.end, closeTo(1500, 1));
    });

    test('the other way round is still left out', () {
      final back = _trail(_at(1500), _at(500), path: path.reversed.toList());
      expect(rememberedStretches(points, cumulative, [back]), isEmpty);
    });

    test('a turn within 25 m of the start leaves no stretch', () {
      final turn = [_at(0), _at(510), _at(510, east: 1000)];
      expect(rememberedStretches(turn, cumulativeDistances(turn), [old]), isEmpty);
    });

    test('without a path the end must still lie on the route', () {
      final turn = [_at(0), _at(900), _at(900, east: 1000)];
      expect(rememberedStretches(turn, cumulativeDistances(turn), [_trail(_at(500), _at(1500))]),
          isEmpty);
    });
  });

  group('saving the path', () {
    test('a stretch with a path is read back with it', () {
      final t = _trail(_at(0), _at(100), path: [_at(0), _at(50), _at(100)]);
      expect(OwnTrail.decode(t.encode())!.path, hasLength(3));
      expect(OwnTrail.decode(t.encode())!.path[1].latitude, closeTo(_at(50).latitude, 1e-9));
    });

    test('an old entry without a path is still read', () {
      final raw = '{"sign":50,"kmh":50,"road":"urban","from":[50.0,10.0],"to":[50.01,10.0],'
          '"start":1,"end":2}';
      final t = OwnTrail.decode(raw)!;
      expect(t.path, isEmpty);
      expect(t.to, isNotNull);
    });

    test('points closer than 20 m to the last are dropped, the number is capped', () {
      final path = <LatLng>[];
      expect(addPathPoint(path, _at(0)), isTrue);
      expect(addPathPoint(path, _at(10)), isFalse);
      expect(addPathPoint(path, _at(25)), isTrue);
      for (var i = 0; i < maxPathPoints + 10; i++) {
        addPathPoint(path, _at(100 + i * 30.0));
      }
      expect(path, hasLength(maxPathPoints));
    });
  });
}
