import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/bend_watch.dart';
import 'package:navi/logic/game/sign_kind.dart';

void main() {
  /// Drives 10 m with each of [headings]; the number of the first at which it is done.
  int? done(SignKind kind, List<double?> headings) {
    final bend = BendWatch(kind);
    for (final (i, h) in headings.indexed) {
      if (bend.drive(10, h)) return i;
    }
    return null;
  }

  List<double> straight(double h, [int n = 8]) => List.filled(n, h);

  test('a bend is done when the road is straight behind it', () {
    final way = [...straight(0), 10.0, 25.0, 40.0, 55.0, ...straight(60)];
    expect(done(SignKind.curve, way), inInclusiveRange(13, 16));
    expect(done(SignKind.curveRight, way), isNotNull);
    expect(done(SignKind.curveLeft, way), isNull, reason: 'the other side');
  });

  test('over north, and with a fix without a direction', () {
    expect(done(SignKind.curveLeft, [...straight(20), 5, null, 350, 335, ...straight(330)]), isNotNull);
  });

  test('a straight road and a wobbling direction are no bend', () {
    expect(done(SignKind.curve, [for (var i = 0; i < 60; i++) i.isEven ? 0 : 6]), isNull);
    expect(done(SignKind.curve, [...straight(0), 6, 12, ...straight(14, 20)]), isNull);
  });

  test('a bend to the other side first is not the one of the sign', () {
    final way = [0.0, 10.0, 20.0, 30.0, 20.0, 0.0, 340.0, 320.0, ...straight(300)];
    expect(done(SignKind.curveLeft, way), greaterThan(7));
  });

  test('a double bend is done behind the second one', () {
    final first = [...straight(0), 15.0, 30.0, 45.0];
    expect(done(SignKind.doubleCurveLeft, [...first, ...straight(50)]), isNull);
    expect(done(SignKind.doubleCurveLeft, [...first, 30.0, 15.0, 0.0, ...straight(355)]), greaterThan(13));
  });
}
