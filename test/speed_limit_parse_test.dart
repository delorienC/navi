import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/speed_limit.dart';

void main() {
  test('plain numbers and units', () {
    expect(parseMaxSpeed('50'), const SpeedLimit.kmh(50));
    expect(parseMaxSpeed(' 120 '), const SpeedLimit.kmh(120));
    expect(parseMaxSpeed('30 km/h'), const SpeedLimit.kmh(30));
    expect(parseMaxSpeed('30kmh'), const SpeedLimit.kmh(30));
  });

  test('miles per hour are converted to km/h', () {
    expect(parseMaxSpeed('30 mph'), const SpeedLimit.kmh(48));
    expect(parseMaxSpeed('70 MPH'), const SpeedLimit.kmh(113));
  });

  test('German implicit values', () {
    expect(parseMaxSpeed('DE:urban'), const SpeedLimit.kmh(50));
    expect(parseMaxSpeed('DE:rural'), const SpeedLimit.kmh(100));
    expect(parseMaxSpeed('DE:living_street'), const SpeedLimit.kmh(7));
    expect(parseMaxSpeed('DE:zone30'), const SpeedLimit.kmh(30));
    expect(parseMaxSpeed('DE:motorway'), SpeedLimit.none);
  });

  test('no limit is its own state, not zero', () {
    expect(parseMaxSpeed('none'), SpeedLimit.none);
    expect(SpeedLimit.none.kmh, isNull);
    expect(SpeedLimit.none, isNot(SpeedLimit.unknown));
  });

  test('walk means walking pace', () {
    expect(parseMaxSpeed('walk'), const SpeedLimit.kmh(7));
  });

  test('anything unclear is unknown, never guessed', () {
    for (final v in [
      null,
      '',
      'signals',
      'variable',
      'AT:urban',
      'FR:rural',
      '50;70',
      '30-50',
      '0',
      '500',
      'abc',
      '50 knots',
    ]) {
      expect(parseMaxSpeed(v), SpeedLimit.unknown, reason: '$v');
    }
  });

  test('a conditional limit is not showable', () {
    final c = parseMaxSpeed('100').asConditional();
    expect(c.kmh, 100);
    expect(c.conditional, isTrue);
    expect(c.showable, isFalse);
    expect(c, isNot(const SpeedLimit.kmh(100)));
    expect(const SpeedLimit.kmh(100).showable, isTrue);
    expect(SpeedLimit.none.showable, isTrue);
    expect(SpeedLimit.unknown.showable, isFalse);
  });
}
