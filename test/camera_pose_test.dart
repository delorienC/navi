import 'dart:async';
import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_level.dart';
import 'package:navi/logic/camera_pose.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/drive_hints.dart' show Axes;
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/services/sign_reader/sign_arch.dart';
import 'package:navi/texts_camera.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_camera.dart';
import 'support/north_drive.dart';

/// The camera finds the end of the road by itself while the car is driven.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deg = math.pi / 180;
  late StreamController<Axes> felt, turns;
  Axes? feels;

  /// A phone lying across, turned to the left and up, in a car that gets [faster].
  Axes phone({double left = 0, double up = 0, double faster = 0}) {
    final (l, u) = (left * deg, up * deg);
    // Ahead and up of the car, seen from the phone.
    final ahead = (x: math.sin(l), y: -math.sin(u) * math.cos(l), z: -math.cos(u) * math.cos(l));
    final right = ahead.x * faster, above = math.cos(u) * 9.81 + ahead.y * faster;
    return (x: above, y: -right, z: -math.sin(u) * 9.81 + ahead.z * faster);
  }

  void drive(
    void Function(NaviController c, NorthDrive d, FakeAsync a, CameraWatch Function() watch, FakeCamera cam) body,
  ) {
    northDrive((c, d, a) {
      felt = StreamController.broadcast(sync: true);
      turns = StreamController.broadcast(sync: true);
      final camera = FakeCamera();
      DateTime now() => a.getClock(DateTime(2026)).now();
      final made = <CameraWatch>[];
      CameraWatch watch() {
        final pose = CameraPose(now, () => felt.stream, () => turns.stream);
        final w = CameraWatch(camera, now: now, pose: pose)
          ..attach(c)
          ..use(true);
        made.add(w);
        a.flushMicrotasks();
        return w;
      }

      final sensors = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (feels case final now?) {
          turns.add((x: .001, y: 0, z: 0));
          felt.add(now);
        }
      });
      body(c, d, a, watch, camera);
      sensors.cancel();
      for (final w in made) {
        w.dispose();
      }
      a.flushMicrotasks();
    });
  }

  /// Drives on to [m]; between [from] and [to] m/s, faster or slower by 2 m/s each second.
  double at = 0;
  void go(NorthDrive d, FakeAsync a, double speed, int seconds, {double left = 0, double up = 0}) {
    for (var i = 0; i < seconds; i++) {
      d.speed += (speed - d.speed).clamp(-2.0, 2.0);
      // The place comes first, then the second that leads to the next one.
      feels = phone(left: left, up: up, faster: (speed - d.speed).clamp(-2.0, 2.0));
      at += d.speed;
      d.to(at);
    }
  }

  setUp(() {
    at = 0;
    feels = null;
  });

  void startAt(NorthDrive d) {
    d.to(600);
    at = 600;
  }

  test('braking and speeding up move the arch to where the road ends', () {
    drive((c, d, a, watch, camera) {
      final w = watch();
      startAt(d);
      go(d, a, 20, 4, left: 8, up: 2);
      expect(w.aimState, AimState.height);
      expect(c.mic.banner, isNull);
      for (var i = 0; i < 2; i++) {
        go(d, a, 8, 8, left: 8, up: 2);
        go(d, a, 20, 8, left: 8, up: 2);
      }
      expect(w.aimState, AimState.aligned);
      final end = camera.ends.last;
      expect(end.dx, closeTo(math.tan(8 * deg) * CameraLevel.focal, .03));
      expect(end.dy, closeTo(math.tan(2 * deg) * CameraLevel.focal, .03));
      expect(w.aimChosen, isFalse, reason: 'nothing the driver chose');
    });
  });

  test('the word on it waits for what is told already and comes once', () {
    drive((c, d, a, watch, camera) {
      watch();
      startAt(d);
      var told = 0;
      String? was;
      c.mic.addListener(() {
        final now = c.mic.banner;
        if (now == CameraTexts.aimed && was != now) told++;
        was = now;
      });
      for (var i = 0; i < 4; i++) {
        go(d, a, 8, 8, left: 8);
        go(d, a, 20, 8, left: 8);
      }
      expect(told, 1);
    });
  });

  test('the next drive knows it at once, if the phone sits as before', () {
    drive((c, d, a, watch, camera) {
      final w = watch();
      startAt(d);
      go(d, a, 8, 8, left: 8);
      go(d, a, 20, 8, left: 8);
      final end = camera.ends.last;
      w.use(false);
      a.elapse(const Duration(seconds: 1));
      final next = watch();
      go(d, a, 20, 4, left: 8);
      expect(next.aimState, AimState.aligned);
      expect((camera.ends.last - end).distance, lessThan(.02));
    });
  });

  test('what the driver pulled counts more, until the phone sits another way', () {
    drive((c, d, a, watch, camera) {
      final w = watch();
      startAt(d);
      go(d, a, 20, 4);
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      w.aimAt(const Offset(.4, .8));
      w.keepAim();
      w.align(false);
      go(d, a, 20, 4);
      expect(w.aimState, AimState.byHand);
      final mine = camera.ends.last;
      go(d, a, 8, 8, left: 8);
      go(d, a, 20, 8, left: 8);
      expect((w.aimState, camera.ends.last), (AimState.byHand, mine));
      go(d, a, 20, 20, up: 14);
      expect(w.aimState, isNot(AimState.byHand));
    });
  });

  test('too close to the edge, flat, or without sensors: told after a while, in few words', () {
    for (final (left, up, silent, state) in [
      (30.0, 0.0, false, AimState.edge),
      (0.0, -80.0, false, AimState.flat),
      (0.0, 0.0, true, AimState.blind),
    ]) {
      at = 0;
      feels = null;
      drive((c, d, a, watch, camera) {
        final w = watch();
        startAt(d);
        final told = <String?>{};
        c.mic.addListener(() => told.add(c.mic.banner));
        for (var i = 0; i < 4; i++) {
          if (silent) {
            at += 300;
            d.to(at);
          } else {
            go(d, a, 8, 8, left: left, up: up);
            go(d, a, 20, 8, left: left, up: up);
          }
        }
        expect(w.aimState, state);
        expect(told, contains(CameraTexts.aimLater), reason: '$state');
        expect(w.aimOff, state == AimState.edge ? RoadOff.right : null);
      });
    }
  });

  test('an end chosen before, for no matter how the phone sat, is forgotten', () {
    drive((c, d, a, watch, camera) {
      SharedPreferences.getInstance().then((p) => p.setStringList('camera_ends', ['0 0.1 0.05']));
      a.flushMicrotasks();
      final w = watch();
      startAt(d);
      go(d, a, 20, 2);
      expect(w.aimState, AimState.height);
    });
  });
}
