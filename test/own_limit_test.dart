import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/speed_limit.dart';

void main() {
  var now = DateTime(2026, 12, 21, 9);
  late OwnLimit own;
  const rural = RoadClass.rural;
  const k100 = SpeedLimit.kmh(100);
  const k70 = SpeedLimit.kmh(70);
  const k50 = SpeedLimit.kmh(50);

  setUp(() {
    now = DateTime(2026, 12, 21, 9);
    own = OwnLimit(() => now, blinkFor: const Duration(seconds: 10));
  });

  group('signs', () {
    test('each road class offers its own signs', () {
      expect(tempoSigns(RoadClass.urban), [30, 50, 60, 70]);
      expect(tempoSigns(RoadClass.rural), [60, 70, 80, 100, liftSign]);
      expect(tempoSigns(RoadClass.motorway), [100, 120, 130, liftSign]);
    });

    test('a guessed road class gets a fixed row with 30 and 50 and more', () {
      for (final c in RoadClass.values) {
        expect(signRow(c, guessed: true), [30, 50, 70, 100, moreSign]);
      }
      expect(signRow(RoadClass.rural, guessed: false), tempoSigns(RoadClass.rural));
      expect(moreSigns, [60, 80, 120, 130, liftSign]);
    });

    test('lifting means 100 on a rural road and no limit on a motorway', () {
      own.tap(liftSign, RoadClass.rural, SpeedLimit.unknown);
      expect(own.limit, k100);
      own.clear();
      own.tap(liftSign, RoadClass.motorway, SpeedLimit.unknown);
      expect(own.limit, SpeedLimit.none);
    });
  });

  group('setting', () {
    test('nothing is set at the start', () {
      expect(own.active, isFalse);
      expect(own.limit, isNull);
    });

    test('a tap sets the limit from that moment on, with or without OSM data', () {
      expect(own.tap(70, rural, SpeedLimit.unknown), isTrue);
      expect(own.sign, 70);
      expect(own.limit, k70);
      expect(own.blinking, isFalse);
    });

    test('tapping the active sign again switches the own limit off', () {
      own.tap(70, rural, k100);
      expect(own.tap(70, rural, k100), isTrue);
      expect(own.active, isFalse);
      expect(own.limit, isNull);
    });

    test('a tap on another sign replaces the value', () {
      own.tap(70, rural, k100);
      own.tap(80, rural, k100);
      expect(own.limit, const SpeedLimit.kmh(80));
    });
  });

  group('change of the road class', () {
    test('leaving the town for the motorway makes the own sign blink', () {
      own.tap(50, RoadClass.urban, SpeedLimit.unknown);
      expect(own.observe(SpeedLimit.unknown, road: RoadClass.motorway), isTrue);
      expect(own.blinking, isTrue);
      expect(own.limit, k50);
    });

    test('the same road class does not blink', () {
      own.tap(50, RoadClass.urban, SpeedLimit.unknown);
      own.observe(SpeedLimit.unknown, road: RoadClass.urban);
      expect(own.blinking, isFalse);
    });

    test('a guessed class (none passed) does not blink', () {
      own.tap(50, RoadClass.urban, SpeedLimit.unknown);
      own.observe(SpeedLimit.unknown);
      expect(own.blinking, isFalse);
    });

    test('after a restore the first known class is only noted', () {
      own.restore(50, k50);
      own.observe(SpeedLimit.unknown, road: RoadClass.urban);
      expect(own.blinking, isFalse);
      own.observe(SpeedLimit.unknown, road: RoadClass.motorway);
      expect(own.blinking, isTrue);
    });

    test('a kept value blinks again at the next change of class', () {
      own.tap(50, RoadClass.urban, SpeedLimit.unknown);
      own.observe(SpeedLimit.unknown, road: RoadClass.rural);
      own.tap(50, RoadClass.rural, SpeedLimit.unknown);
      expect(own.blinking, isFalse);
      own.observe(SpeedLimit.unknown, road: RoadClass.motorway);
      expect(own.blinking, isTrue);
    });
  });

  group('change of the OpenStreetMap value', () {
    setUp(() {
      own.tap(70, rural, k100);
    });

    test('the same value does not blink', () {
      own.observe(k100);
      expect(own.blinking, isFalse);
    });

    test('a changed value makes the sign blink and the own value stays meanwhile', () {
      expect(own.observe(k50), isTrue);
      expect(own.blinking, isTrue);
      expect(own.limit, k70);
      now = now.add(const Duration(seconds: 9));
      own.observe(k50);
      expect(own.limit, k70);
    });

    test('tapping while it blinks keeps the own value and stops the blinking', () {
      own.observe(k50);
      expect(own.tap(70, rural, k50), isTrue);
      expect(own.blinking, isFalse);
      now = now.add(const Duration(minutes: 5));
      own.observe(k50);
      expect(own.limit, k70);
    });

    test('a kept value blinks again at the next change', () {
      own.observe(k50);
      own.tap(70, rural, k50);
      own.observe(k100);
      expect(own.blinking, isTrue);
    });

    test('without a reaction the OpenStreetMap value applies after the blinking time', () {
      own.observe(k50);
      now = now.add(const Duration(seconds: 10));
      expect(own.observe(k50), isTrue);
      expect(own.active, isFalse);
      expect(own.limit, isNull);
    });

    test('the timer alone can end the blinking', () {
      own.observe(k50);
      now = now.add(const Duration(seconds: 11));
      expect(own.tick(), isTrue);
      expect(own.active, isFalse);
    });

    test('a further change while blinking does not restart the time', () {
      own.observe(k50);
      now = now.add(const Duration(seconds: 6));
      own.observe(const SpeedLimit.kmh(30));
      expect(own.blinkLeft, const Duration(seconds: 4));
    });

    test('a gap in the data neither blinks nor counts as a change', () {
      own.observe(SpeedLimit.unknown);
      own.observe(k100.asConditional());
      own.observe(k100);
      expect(own.blinking, isFalse);
    });

    test('a new value that equals the own one neither blinks nor removes it', () {
      own.observe(k70);
      expect(own.blinking, isFalse);
      expect(own.limit, k70);
      own.observe(k50);
      expect(own.blinking, isTrue);
    });
  });

  group('without OSM value at the tap', () {
    test('the first value that arrives later is the reference, no blinking', () {
      own.tap(70, rural, SpeedLimit.unknown);
      own.observe(k100);
      expect(own.blinking, isFalse);
      own.observe(k50);
      expect(own.blinking, isTrue);
    });
  });

  test('restore brings a saved value back without blinking', () {
    own.restore(120, const SpeedLimit.kmh(120));
    expect(own.limit, const SpeedLimit.kmh(120));
    own.observe(k100);
    expect(own.blinking, isFalse);
  });
}
