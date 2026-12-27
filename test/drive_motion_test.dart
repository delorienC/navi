import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/drive_motion.dart';

/// The phone lies flat: gravity along z. [ax] is a horizontal acceleration,
/// [yaw] the turn rate around the vertical axis.
void feed(
  DriveMotion m,
  Duration from,
  Duration to, {
  double ax = 0,
  double ay = 0,
  double yaw = 0,
  Duration step = const Duration(milliseconds: 20),
}) {
  for (var t = from; t < to; t += step) {
    m.sample(t, ax: ax, ay: ay, az: 9.81, gx: 0, gy: 0, gz: yaw);
  }
}

const ms = Duration(milliseconds: 1);
const s = Duration(seconds: 1);

void main() {
  late DriveMotion m;

  setUp(() {
    m = DriveMotion();
    feed(m, Duration.zero, s * 3); // learn the gravity at rest
  });

  group('curve', () {
    test('a fast curve (0.45 g) warns after half a second', () {
      m.speed(s * 3, 20); // 72 km/h
      // lateral = v * yaw = 20 * 0.22 = 4.4 m/s2
      feed(m, s * 3, s * 3 + ms * 300, ay: 4.4, yaw: 0.22);
      expect(m.curveHint, isFalse);
      feed(m, s * 3 + ms * 300, s * 4, ay: 4.4, yaw: 0.22);
      expect(m.curveHint, isTrue);
    });

    test('a calm curve (0.25 g) does not warn', () {
      m.speed(s * 3, 20);
      feed(m, s * 3, s * 6, ay: 2.4, yaw: 0.12);
      expect(m.curveHint, isFalse);
    });

    test('the warning ends one second after the curve eases below 0.3 g', () {
      m.speed(s * 3, 20);
      feed(m, s * 3, s * 4, ay: 4.4, yaw: 0.22);
      feed(m, s * 4, s * 4 + ms * 500, ay: 2.0, yaw: 0.1);
      expect(m.curveHint, isTrue);
      feed(m, s * 4 + ms * 500, s * 5 + ms * 200, ay: 2.0, yaw: 0.1);
      expect(m.curveHint, isFalse);
    });

    test('without a gyroscope the course of the positions shows a fast curve', () {
      m.speed(s * 3, 14); // 50 km/h, the gyroscope stays at 0
      for (var i = 0; i <= 4; i++) {
        m.course(s * 3 + ms * (500 * i), 30.0 * i); // 60 degrees per second
      }
      expect(m.curveHint, isTrue);
    });

    test('a straight motorway with a jittering course does not warn', () {
      m.speed(s * 3, 36); // 130 km/h
      for (var i = 0; i <= 20; i++) {
        m.course(s * 3 + s * i, i.isEven ? 359.0 : 1.0);
      }
      expect(m.curveHint, isFalse);
    });

    test('the course turning across north counts the short way', () {
      m.speed(s * 3, 8); // 29 km/h: 20 degrees a second is calm
      m.course(s * 3, 350);
      m.course(s * 4, 10); // 20 degrees, not 340
      m.course(s * 5, 30);
      expect(m.curveHint, isFalse);
    });

    test('turning the phone in the hand while standing does not warn', () {
      m.speed(s * 3, 0);
      feed(m, s * 3, s * 5, yaw: 2.0);
      expect(m.curveHint, isFalse);
    });
  });

  group('full braking', () {
    test('braking with 7 m/s2 from 80 km/h shows the hazard sign', () {
      m.speed(s * 3, 22.2);
      feed(m, s * 3, s * 3 + ms * 500, ax: -7);
      m.speed(s * 3 + ms * 500, 19);
      feed(m, s * 3 + ms * 500, s * 4, ax: -7);
      expect(m.brakeHint, isTrue);
    });

    test('the hazard sign stays for a while and then goes', () {
      m.speed(s * 3, 22.2);
      feed(m, s * 3, s * 3 + ms * 500, ax: -7);
      m.speed(s * 3 + ms * 500, 19);
      feed(m, s * 3 + ms * 500, s * 4, ax: -7);
      feed(m, s * 4, s * 9);
      expect(m.brakeHint, isTrue);
      feed(m, s * 9, s * 11);
      expect(m.brakeHint, isFalse);
    });

    test('after the sign went, a new full braking within 10 s is not shown again', () {
      m.speed(s * 3, 22.2);
      feed(m, s * 3, s * 3 + ms * 500, ax: -7);
      m.speed(s * 3 + ms * 500, 19);
      feed(m, s * 3 + ms * 500, s * 11);
      m.speed(s * 11, 22.2);
      feed(m, s * 11, s * 11 + ms * 500, ax: -7);
      m.speed(s * 11 + ms * 500, 19);
      feed(m, s * 11 + ms * 500, s * 12, ax: -7);
      expect(m.brakeHint, isFalse);
    });

    test('normal braking (3 m/s2) does not', () {
      m.speed(s * 3, 22.2);
      feed(m, s * 3, s * 4, ax: -3);
      m.speed(s * 4, 19);
      feed(m, s * 4, s * 5, ax: -3);
      expect(m.brakeHint, isFalse);
    });

    test('hard braking in town (below 50 km/h) does not', () {
      m.speed(s * 3, 11);
      feed(m, s * 3, s * 3 + ms * 500, ax: -7);
      m.speed(s * 3 + ms * 500, 8);
      feed(m, s * 3 + ms * 500, s * 4, ax: -7);
      expect(m.brakeHint, isFalse);
    });

    test('strong acceleration is not braking', () {
      m.speed(s * 3, 15);
      feed(m, s * 3, s * 3 + ms * 500, ax: 7);
      m.speed(s * 3 + ms * 500, 18);
      feed(m, s * 3 + ms * 500, s * 4, ax: 7);
      expect(m.brakeHint, isFalse);
    });

    test('a pothole (a short jolt) is not braking', () {
      m.speed(s * 3, 22.2);
      feed(m, s * 3, s * 3 + ms * 100, ax: -9);
      feed(m, s * 3 + ms * 100, s * 4);
      m.speed(s * 4, 22);
      expect(m.brakeHint, isFalse);
    });
  });

  test('the phone may sit at any angle in the holder', () {
    // Upright in landscape: gravity along x. A curve turns around x.
    final upright = DriveMotion();
    for (var t = Duration.zero; t < s * 3; t += ms * 20) {
      upright.sample(t, ax: 9.81, ay: 0, az: 0, gx: 0, gy: 0, gz: 0);
    }
    upright.speed(s * 3, 20);
    for (var t = s * 3; t < s * 4; t += ms * 20) {
      upright.sample(t, ax: 9.81, ay: 0, az: 4.4, gx: 0.22, gy: 0, gz: 0);
    }
    expect(upright.curveHint, isTrue);
  });
}
