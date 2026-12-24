import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Where the map looks while driving, with or without a destination: the
/// arrow stands [shift] pixels below the middle, so more road is seen ahead.
/// [bearing] is the direction that is up on the screen (0 = north).
({LatLng center, double zoom, double rotation}) driveCamera({
  required LatLng me,
  required double zoom,
  required double bearing,
  required double shift,
}) {
  final metersPerPixel = 156543.03392 * math.cos(me.latitude * math.pi / 180) / math.pow(2, zoom);
  return (
    center: const Distance().offset(me, shift * metersPerPixel, bearing),
    zoom: zoom,
    rotation: -bearing,
  );
}

/// A free drive has no arrival bar: its controls stand 16 dp above the safe
/// area, not 36 dp above a panel. This is the panel height that says so.
double freeDrivePanel(double safeBottom) => safeBottom - 20;
