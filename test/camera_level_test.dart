import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/axes_math.dart';
import 'package:navi/logic/camera_level.dart';
import 'package:navi/logic/drive_hints.dart' show Axes;

const _deg = math.pi / 180, _g = 9.81;

/// A phone in a holder in a car. The car: x to the right, y up, z to the back.
class _Phone {
  final level = CameraLevel();
  final noise = math.Random(7);
  Duration t = Duration.zero;
  double speed = 0, course = 0;
  late Axes _x, _y, _z;

  /// The phone upright and the camera ahead, then turned to the left by [left], looking
  /// up by [up] and leaning by [lean] (degrees).
  _Phone({double left = 0, double up = 0, double lean = 0, bool landscape = false}) {
    hold(left: left, up: up, lean: lean, landscape: landscape);
  }

  void hold({double left = 0, double up = 0, double lean = 0, bool landscape = false}) {
    Axes turned(Axes v, Axes round, double by) =>
        v * math.cos(by) + round.cross(v) * math.sin(by) + round * (round.dot(v) * (1 - math.cos(by)));
    const x = (x: 1.0, y: 0.0, z: 0.0), y = (x: 0.0, y: 1.0, z: 0.0), z = (x: 0.0, y: 0.0, z: 1.0);
    // Lying with its top to the left its right side is up.
    Axes at(Axes v) {
      final leant = turned(v, z, (landscape ? 90 : 0) * _deg + lean * _deg);
      return turned(turned(leant, x, up * _deg), y, left * _deg);
    }

    _x = at(x);
    _y = at(y);
    _z = at(z);
  }

  Axes _felt(Axes v) => (x: v.dot(_x), y: v.dot(_y), z: v.dot(_z));

  /// Drives [seconds] with [faster] (m/s2) more speed, on a [slope] (share) and turning
  /// by [rate] (rad/s, to the left). The GPS is [late] by so many seconds.
  final _told = <double>[];
  void drive(
    int seconds, {
    double faster = 0,
    double slope = 0,
    double rate = 0,
    int late = 0,
    double shake = .6,
    bool gaps = false,
    bool told = true,
  }) {
    for (var s = 0; s < seconds; s++) {
      for (var i = 0; i < 20; i++) {
        t += const Duration(milliseconds: 50);
        speed = math.max(0, speed + faster * .05);
        course -= rate * .05 / _deg;
        double n() => (noise.nextDouble() - .5) * 2 * shake;
        final car = (x: -speed * rate + n(), y: _g + n(), z: -(faster + slope * _g) + n());
        level.sample(t, _felt(car), _felt((x: n() * .01, y: rate + n() * .01, z: n() * .01)));
      }
      _told.add(speed);
      if (!told || gaps && noise.nextInt(3) == 0) continue;
      level.speed(t, _told[math.max(0, _told.length - 1 - late)], speed > 1 ? course % 360 : null);
    }
  }

  /// Turned by hand while the car stands, in two seconds.
  void turn({double left = 0, double up = 0, double fromLeft = 0, double fromUp = 0}) {
    for (var i = 1; i <= 40; i++) {
      t += const Duration(milliseconds: 50);
      final done = i / 40;
      hold(left: fromLeft + (left - fromLeft) * done, up: fromUp + (up - fromUp) * done);
      final rate = (x: 0.0, y: (left - fromLeft) * _deg / 2, z: 0.0);
      final side = ((up - fromUp) * _deg / 2);
      level.sample(t, _felt((x: 0, y: _g, z: 0)), _felt(rate) + (x: side, y: 0, z: 0));
    }
  }
}

/// Where the road ends for a camera turned to the left and up, upright.
Offset _road(double left, double up) =>
    Offset(math.tan(left * _deg) / math.cos(up * _deg), math.tan(up * _deg)) * CameraLevel.focal;

Matcher _near(Offset o, [double within = .03]) =>
    predicate<Offset?>((v) => v != null && (v - o).distance <= within, 'within $within of $o');

void main() {
  test('nothing is known before the sensors tell', () {
    final l = CameraLevel();
    expect((l.up, l.found, l.endAt(90)), (null, false, null));
  });

  for (final up in [0.0, 5.0, -8.0]) {
    test('while the car stands the height is known, the side is not: camera up by $up', () {
      final p = _Phone(up: up, left: 12)..drive(4, shake: .1);
      expect(p.level.found, isFalse);
      expect(p.level.endAt(90), _near(Offset(0, _road(0, up).dy), .01));
    });
  }

  for (final left in [0.0, 12.0, -20.0]) {
    test('driving off tells the side, turned to the left by $left, also if the GPS is late', () {
      for (final late in [0, 1, 2]) {
        final p = _Phone(left: left, up: 4)
          ..drive(5)
          ..drive(8, faster: 1.6, late: late)
          ..drive(20, late: late)
          ..drive(6, faster: -1.5, late: late);
        expect(p.level.found, isTrue, reason: 'late $late');
        expect(p.level.endAt(90), _near(_road(left, 4), .04), reason: 'late $late');
      }
    });
  }

  test('fixes that come now and then are enough', () {
    final p = _Phone(left: -12)..drive(5);
    for (var i = 0; i < 4; i++) {
      p
        ..drive(7, faster: 1.6, late: 1, gaps: true)
        ..drive(7, faster: -1.5, late: 1, gaps: true);
    }
    expect(p.level.found, isTrue);
    expect(p.level.endAt(90), _near(_road(-12, 0), .04));
  });

  test('lying across, and upside down the other way', () {
    final p = _Phone(left: 15, up: 3, landscape: true)
      ..drive(5)
      ..drive(8, faster: 1.6)
      ..drive(5);
    expect(p.level.endAt(0), _near(_road(15, 3)));
    expect(p.level.endAt(90), isNull, reason: 'the picture does not lie like this');
  });

  test('a hill at the start does not stay in it', () {
    final p = _Phone(left: 10)
      ..drive(6, slope: .08)
      ..drive(8, faster: 1.5, slope: .08);
    for (final slope in [-.05, .03, 0.0, .05, -.03, 0.0]) {
      p
        ..drive(25, slope: slope)
        ..drive(3, faster: -1.5, slope: slope)
        ..drive(3, faster: 1.5, slope: slope);
    }
    expect(p.level.endAt(90), _near(_road(10, 0), .035));
    p.drive(20, faster: -1.5);
    final before = p.level.endAt(90)!;
    p.drive(120, slope: .1); // stands on a hill
    expect((p.level.endAt(90)! - before).distance, lessThan(.03));
  });

  test('curves alone tell nothing, and do not bend what is found', () {
    final p = _Phone(left: 10)
      ..speed = 14
      ..drive(60, rate: .15);
    expect(p.level.found, isFalse);
    p
      ..drive(6, faster: -1.5)
      ..drive(6, faster: 1.5)
      ..drive(30, rate: -.15);
    expect(p.level.endAt(90), _near(_road(10, 0), .04));
  });

  test('speeding up in the same gentle curve again and again does not bend it', () {
    final p = _Phone(left: 10)..speed = 8;
    for (var i = 0; i < 8; i++) {
      for (var s = 0; s < 6; s++) {
        p.drive(1, faster: 1.2, rate: .2 / p.speed);
      }
      p
        ..drive(6)
        ..drive(6, faster: -1.2)
        ..drive(6);
    }
    expect(p.level.found, isTrue);
    expect(p.level.endAt(90), _near(_road(10, 0), .04));
  });

  test('driving off into a curve while the GPS says nothing loses nothing', () {
    // In a garage it is slow and silent for long.
    for (final (silent, faster) in [(5, .8), (20, .15)]) {
      final p = _Phone(left: 8)
        ..drive(5)
        ..drive(8, faster: 1.6)
        ..drive(8, faster: -1.6)
        ..drive(8);
      final before = p.level.endAt(90)!;
      p
        ..drive(silent, faster: faster, rate: -.3, told: false)
        ..drive(6);
      expect(p.level.found, isTrue, reason: 'silent for $silent s');
      expect((p.level.endAt(90)! - before).distance, lessThan(.03), reason: 'silent for $silent s');
    }
  });

  test('constant speed tells nothing', () {
    final p = _Phone(left: 10)
      ..speed = 20
      ..drive(300);
    expect(p.level.found, isFalse);
  });

  test('the driver turns the phone while the car stands: the road goes along', () {
    final p = _Phone()
      ..drive(5)
      ..drive(8, faster: 1.6)
      ..drive(8, faster: -1.6)
      ..drive(4)
      ..turn(left: 8, up: 5);
    expect(p.level.found, isTrue);
    expect(p.level.endAt(90), _near(_road(8, 5), .035));
  });

  test('turning right after driving off is the car, not the hand of the driver', () {
    for (final late in [0, 1, 2]) {
      final p = _Phone(left: 8)
        ..drive(5)
        ..drive(8, faster: 1.6)
        ..drive(8, faster: -1.6)
        ..drive(8);
      final before = p.level.endAt(90)!;
      p
        ..drive(4, faster: 1.5, rate: -.35, late: late)
        ..drive(5, late: late);
      expect(p.level.found, isTrue, reason: 'late $late');
      expect((p.level.endAt(90)! - before).distance, lessThan(.03), reason: 'late $late');
    }
  });

  test('put back another way all begins anew; put back as before it is known again', () {
    final p = _Phone(left: 10)
      ..drive(5)
      ..drive(8, faster: 1.6)
      ..drive(5);
    final kept = p.level.keeps;
    expect(kept, isNotNull);
    p
      ..hold(left: -15, up: 15)
      ..drive(10);
    expect(p.level.found, isFalse);
    expect(p.level.endAt(90)!.dy, closeTo(_road(0, 15).dy, .03));

    final next = _Phone(left: 10)..level.kept = kept;
    next.drive(3);
    expect(next.level.found, isTrue);
    expect(next.level.endAt(90), _near(_road(10, 0)));
    expect(next.level.keeps, isNull, reason: 'nothing new to keep');
    final other = _Phone(up: 12)..level.kept = kept;
    expect((other..drive(3)).level.found, isFalse);
  });

  test('flat on the seat it sees no road', () {
    final p = _Phone(up: -85)..drive(5);
    expect(p.level.endAt(90), isNull);
  });
}
