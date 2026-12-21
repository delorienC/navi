import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/drive_hints.dart';

/// A stopwatch the test moves by hand.
class _Clock extends Stopwatch {
  Duration now = Duration.zero;
  @override
  Duration get elapsed => now;
}

void main() {
  late StreamController<Axes> acc, gyro;
  late _Clock clock;
  late DriveHints hints;
  late int brakes;

  setUp(() {
    acc = StreamController<Axes>.broadcast(sync: true);
    gyro = StreamController<Axes>.broadcast(sync: true);
    clock = _Clock();
    brakes = 0;
    hints = DriveHints(accelerometer: () => acc.stream, gyroscope: () => gyro.stream, clock: clock)
      ..onBrake = () => brakes++;
  });

  tearDown(() => hints.dispose());

  void feed(int toMs, {double ax = 0}) {
    while (clock.now.inMilliseconds < toMs) {
      acc.add((x: ax, y: 0, z: 9.81));
      clock.now += const Duration(milliseconds: 20);
    }
  }

  test('a full braking shows the hint and calls the voice once', () {
    hints.start();
    feed(3000);
    hints.speed(22.2);
    feed(3500, ax: -7);
    hints.speed(19);
    feed(4000, ax: -7);
    expect(hints.brakeHint, isTrue);
    expect(brakes, 1);
  });

  test('no hints before the start and after the stop', () {
    feed(3000);
    expect(hints.running, isFalse);
    hints.start();
    feed(3000);
    hints.speed(22.2);
    feed(3500, ax: -7);
    hints.speed(19);
    feed(4000, ax: -7);
    hints.stop();
    expect(hints.brakeHint, isFalse);
  });

  test('a phone without sensors shows nothing and does not fail', () {
    final none = DriveHints(
        accelerometer: () => Stream<Axes>.error(UnsupportedError('no sensor')),
        gyroscope: () => const Stream<Axes>.empty(),
        clock: clock);
    none.start();
    expect(none.curveHint, isFalse);
    none.dispose();
  });
}
