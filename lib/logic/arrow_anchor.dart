import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/painting.dart' show EdgeInsets;

/// Where the own arrow sits in the free map area, measured from its top.
const arrowFromTopPortrait = 0.70;
const arrowFromTopLandscape = 0.65;

/// Least air between the arrow and the controls at the bottom (portrait).
const arrowAirBelow = 100.0;

/// Height of the controls at the bottom in portrait: bar, action row and the
/// LED housing above them (digits up to 120 dp plus 24 dp frame).
double driveBottomInset({
  required double width,
  required double panelHeight,
  double sideMargin = 24,
}) {
  final led = math.min((width - sideMargin - 88) / 2, 120.0) + 24;
  return panelHeight + 36 + 64 + 12 + led;
}

/// Where the arrow stands, in dp from the top of the map (which is as high as
/// the screen). Portrait: in the free part between the banners ([topInset],
/// from the screen top) and the controls at the bottom. Landscape: nothing
/// covers the map, so the free part is the screen minus the safe area.
double arrowY(
  Size screen,
  EdgeInsets safe,
  double topInset,
  double panelHeight,
) {
  if (screen.width > screen.height) {
    final free = screen.height - safe.top - safe.bottom;
    return safe.top + free * arrowFromTopLandscape;
  }
  final bottom = driveBottomInset(
    width: screen.width,
    panelHeight: panelHeight,
  );
  final free = math.max(0.0, screen.height - topInset - bottom);
  final y = topInset + free * arrowFromTopPortrait;
  return math.max(
    topInset,
    math.min(y, screen.height - bottom - arrowAirBelow),
  );
}

/// Pixels the map centre has to lie ahead of the arrow so that it stands at [arrowY].
double arrowShift(
  Size screen,
  EdgeInsets safe,
  double topInset,
  double panelHeight,
) => arrowY(screen, safe, topInset, panelHeight) - screen.height / 2;

/// Landscape: width of the column with the destination, without the notch.
const sheetColumn = 340.0;

/// Space around the route when it is fitted into view. On wide screens the
/// destination sheet sits beside the map, so little room is needed at the
/// bottom; a padding taller than the map would zoom out to the whole world.
/// In portrait the [sheet] (its height) covers the bottom, and the round
/// buttons stand on the right (Susi).
EdgeInsets routeFitPadding(Size size, {double sheet = 0}) {
  if (size.width > size.height) return const EdgeInsets.fromLTRB(40, 110, 90, 80);
  final bottom = math.min(math.max(320.0, sheet + 24), math.max(320.0, size.height - 140 - 120));
  return EdgeInsets.fromLTRB(40, 140, 112, bottom);
}

/// How far the middle of the map that is left free lies from the middle of the
/// map: above the [sheet]. In landscape the sheet lies beside the map.
Offset freeMapCenter(Size size, {double sheet = 0}) =>
    size.width > size.height ? Offset.zero : Offset(0, (110 - math.min(sheet, size.height - 200)) / 2);
