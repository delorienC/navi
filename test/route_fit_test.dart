import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/arrow_anchor.dart';

void main() {
  test('portrait keeps room for the sheet at the bottom', () {
    final pad = routeFitPadding(const Size(411, 914));
    expect(pad.bottom, 320);
    expect(pad.right, 112, reason: 'the round buttons');
  });

  test('landscape padding leaves most of the map height for the route', () {
    const size = Size(923, 411);
    final pad = routeFitPadding(size);
    expect(pad.top + pad.bottom, lessThan(size.height / 2));
  });
}
