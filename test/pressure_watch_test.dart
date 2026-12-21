import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/pressure_watch.dart';

class _Clock extends Stopwatch {
  Duration now = Duration.zero;
  @override
  Duration get elapsed => now;
}

void main() {
  late StreamController<double> sensor;
  late _Clock clock;
  late PressureWatch watch;
  late int drops;

  setUp(() {
    sensor = StreamController<double>.broadcast(sync: true);
    clock = _Clock();
    drops = 0;
    watch = PressureWatch(barometer: () => sensor.stream, clock: clock)..onDrop = () => drops++;
  });

  tearDown(() => watch.dispose());

  /// Feeds one reading per 10 s, the pressure moving linearly.
  void run(Duration span, {required double from, required double to}) {
    final steps = span.inSeconds ~/ 10;
    for (var i = 1; i <= steps; i++) {
      clock.now += const Duration(seconds: 10);
      sensor.add(from + (to - from) * i / steps);
    }
  }

  test('shows nothing before a reading came (phone without barometer)', () {
    watch.start();
    expect(watch.hPa, isNull);
    expect(watch.dropping, isFalse);
  });

  test('a failing sensor stream shows nothing and does not throw', () {
    watch.start();
    sensor.add(1013);
    sensor.addError(StateError('no sensor'));
    expect(watch.hPa, isNull);
    expect(watch.running, isFalse);
  });

  test('shows the pressure rounded and tells the listener', () {
    var calls = 0;
    watch.addListener(() => calls++);
    watch.start();
    sensor.add(1013.4);
    expect(watch.hPa!.round(), 1013);
    expect(calls, 1);
    sensor.add(1013.5);
    expect(calls, 1, reason: 'same rounded value, no new notification');
  });

  test('a steady pressure never warns', () {
    watch.start();
    sensor.add(1013);
    run(const Duration(minutes: 90), from: 1013, to: 1011);
    expect(watch.dropping, isFalse);
    expect(drops, 0);
  });

  test('a fast fall warns once and ends when the pressure calms', () {
    watch.start();
    sensor.add(1013);
    run(const Duration(minutes: 30), from: 1013, to: 1009);
    expect(watch.dropping, isTrue);
    expect(drops, 1);
    run(const Duration(minutes: 70), from: 1009, to: 1009);
    expect(watch.dropping, isFalse);
    expect(drops, 1);
  });

  test('a short jump within the first minutes does not warn', () {
    watch.start();
    sensor.add(1013);
    run(const Duration(minutes: 2), from: 1013, to: 1005);
    expect(watch.dropping, isFalse);
  });

  test('stop clears the values', () {
    watch.start();
    sensor.add(1013);
    watch.stop();
    expect(watch.hPa, isNull);
    expect(watch.running, isFalse);
  });

  testWidgets('the message lasts a minute, the arrow stays while it falls', (tester) async {
    watch.start();
    sensor.add(1013);
    run(const Duration(minutes: 30), from: 1013, to: 1009);
    expect(watch.alert, isTrue);
    await tester.pump(const Duration(seconds: 59));
    expect(watch.alert, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(watch.alert, isFalse);
    expect(watch.dropping, isTrue);
  });
}
