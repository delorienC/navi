import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/services/speed_limit.dart';

void main() {
  late OwnLimit own;
  const k100 = SpeedLimit.kmh(100);
  const k70 = SpeedLimit.kmh(70);
  const k50 = SpeedLimit.kmh(50);

  setUp(() => own = OwnLimit());

  group('signs', () {
    test('lifting shows no number', () {
      own.tap(liftSign, k100);
      expect(own.limit, SpeedLimit.none);
      expect(own.limit!.showable && own.limit!.kmh != null, isFalse);
    });
  });

  group('setting', () {
    test('nothing is set at the start', () {
      expect(own.active, isFalse);
      expect(own.limit, isNull);
    });

    test('a tap sets the limit from that moment on, with or without OSM data', () {
      expect(own.tap(70, SpeedLimit.unknown), isTrue);
      expect(own.sign, 70);
      expect(own.limit, k70);
    });

    test('tapping the active sign again switches the own limit off', () {
      own.tap(70, k100);
      expect(own.tap(70, k100), isTrue);
      expect(own.active, isFalse);
      expect(own.limit, isNull);
    });

    test('a tap on another sign replaces the value', () {
      own.tap(70, k100);
      own.tap(80, k100);
      expect(own.limit, const SpeedLimit.kmh(80));
    });
  });

  group('the driver comes first: the map never changes a limit with a number', () {
    test('whatever the map shows, the own value stays', () {
      own.tap(70, k100);
      for (final osm in [k50, k100, const SpeedLimit.kmh(30), SpeedLimit.unknown, SpeedLimit.none]) {
        expect(own.liftOver(osm), isFalse);
        expect(own.limit, k70);
      }
    });

    test('a new map value after a long time does not end it either', () {
      own.tap(70, k100);
      own.liftOver(k50);
      own.liftOver(k100);
      expect(own.sign, 70);
    });

    test('restore brings a saved value back and the map leaves it alone', () {
      own.restore(120, const SpeedLimit.kmh(120));
      expect(own.liftOver(k100), isFalse);
      expect(own.liftOver(k50), isFalse);
      expect(own.limit, const SpeedLimit.kmh(120));
    });
  });

  group('a lifted limit gives way when the map delivers a new value', () {
    setUp(() => own.tap(liftSign, k100));

    test('the same value as when it was lifted: no', () {
      expect(own.liftOver(k100), isFalse);
    });

    test('a different value: yes', () {
      expect(own.liftOver(k50), isTrue);
    });

    test('a gap or a conditional value counts as not read', () {
      expect(own.liftOver(SpeedLimit.unknown), isFalse);
      expect(own.liftOver(k50.asConditional()), isFalse);
    });

    test('without a value at the tap, the first one that arrives is the reference', () {
      own.tap(liftSign, k100); // switches off
      own.tap(liftSign, SpeedLimit.unknown);
      expect(own.liftOver(k100), isFalse);
      expect(own.liftOver(k50), isTrue);
    });
  });
}
