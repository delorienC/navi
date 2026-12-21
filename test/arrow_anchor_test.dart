import 'dart:ui' show Size;

import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/arrow_anchor.dart';

void main() {
  // Pixel 9: 1080x2424 px at 2.625 -> 411 x 923 dp.
  const portrait = Size(411, 923);
  const landscape = Size(923, 411);

  test('portrait: the arrow sits above the controls, below the banner, 70 % down the free part', () {
    const top = 200.0, panel = 80.0;
    final bottom = driveBottomInset(width: portrait.width, panelHeight: panel);
    final y = arrowY(portrait, EdgeInsets.zero, top, panel);
    expect(y, greaterThan(top));
    expect(y, closeTo(top + (portrait.height - top - bottom) * arrowFromTopPortrait, 0.01));
    expect(portrait.height - bottom - y, greaterThanOrEqualTo(arrowAirBelow));
    // The old rule (72 % of the height) would be hidden behind the controls.
    expect(portrait.height * 0.72, greaterThan(portrait.height - bottom));
  });

  test('portrait: a tall banner moves the arrow down, never behind the controls', () {
    final low = arrowY(portrait, EdgeInsets.zero, 150, 80);
    final high = arrowY(portrait, EdgeInsets.zero, 350, 80);
    expect(high, greaterThan(low));
    final bottom = driveBottomInset(width: portrait.width, panelHeight: 80);
    expect(high, lessThanOrEqualTo(portrait.height - bottom - arrowAirBelow));
  });

  test('landscape: 72 % of the height inside the safe area', () {
    const safe = EdgeInsets.only(top: 24, bottom: 16);
    final y = arrowY(landscape, safe, 0, 0);
    expect(y, closeTo(24 + (411 - 40) * arrowFromTopLandscape, 0.01));
    expect(arrowShift(landscape, safe, 0, 0), closeTo(y - 411 / 2, 0.01));
  });
}
