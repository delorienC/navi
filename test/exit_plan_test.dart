import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/exit_plan.dart';
import 'package:navi/logic/remembered_limits.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';

const _m = 1 / 111195.0;
LatLng _at(double north, [double east = 0]) => LatLng(50 + north * _m, 10 + east * _m * 1.556);

void main() {
  group('the limit waits for the exit', () {
    late ExitPlan plan;
    late List<bool> taken;
    setUp(() {
      plan = ExitPlan();
      taken = [];
    });

    void north(double from, double to, {bool slip = false}) {
      for (var m = from; m <= to; m += 10) {
        plan.feed(_at(m), 10, 0, slipRoad: slip);
      }
    }

    /// Turns off at [at] to the east, or to the west.
    void turnOff(double at, {bool west = false}) {
      for (var e = 10.0; e <= 80; e += 10) {
        plan.feed(_at(at, west ? -e : e), 8, west ? 270 : 90, slipRoad: false);
      }
    }

    test('on the slip road it holds, from the second fix on', () {
      north(0, 200);
      plan.set(60, onTake: taken.add);
      north(210, 400);
      expect(taken, isEmpty);
      plan.feed(_at(410), 20, 0, slipRoad: true);
      expect(taken, isEmpty);
      plan.feed(_at(420), 20, 0, slipRoad: true);
      expect(taken, [true]);
      north(430, 600, slip: true);
      expect(taken, [true]);
    });

    test('driving on forgets it', () {
      plan.set(60, onTake: taken.add);
      north(0, 1600);
      expect(plan.waiting, isFalse);
      north(1610, 1700, slip: true);
      expect(taken, isEmpty);
    });

    test('without road data a turn to that side counts, one to the other side does not', () {
      north(0, 200);
      plan.set(60, onTake: taken.add);
      north(210, 300);
      turnOff(300, west: true);
      expect(taken, isEmpty);

      plan.reset();
      north(0, 200);
      plan.set(60, onTake: taken.add);
      north(210, 300);
      turnOff(300);
      expect(taken, [false]);
    });

    test('taken back', () {
      plan.set(60, onTake: taken.add);
      plan.cancel();
      north(0, 100, slip: true);
      expect(taken, isEmpty);
    });
  });

  group('the stretch of an exit', () {
    OwnTrail trail(List<LatLng> path, {bool exit = true}) => OwnTrail(
        sign: 60,
        kmh: 60,
        roadClass: RoadClass.motorway,
        from: path.first,
        to: path.last,
        startedAt: DateTime(2026, 12, 23),
        endedAt: DateTime(2026, 12, 23),
        path: path,
        exit: exit);
    final ramp = [_at(500, 3), _at(600, 15), _at(700, 28), _at(800, 80), _at(850, 150)];

    test('is not found on a route that drives past the exit', () {
      final on = [_at(0), _at(2000)];
      expect(rememberedStretches(on, cumulativeDistances(on), [trail(ramp)]), isEmpty);
    });

    test('is found on a route that takes it', () {
      final off = [_at(0), _at(500), ...ramp.skip(1)];
      expect(rememberedStretches(off, cumulativeDistances(off), [trail(ramp)]), hasLength(1));
    });

    test('is saved as one', () {
      final back = OwnTrail.decode(trail(ramp).encode())!;
      expect(back.exit, isTrue);
      final plain = OwnTrail.decode(trail(ramp, exit: false).encode())!;
      expect(plain.exit, isFalse);
    });
  });
}
