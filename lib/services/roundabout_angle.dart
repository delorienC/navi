import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';

const _in = {'roundabout', 'rotary'}, _out = {'exit roundabout', 'exit rotary'};

/// Gives the roundabouts among [steps] the direction in which the route leaves
/// them, measured on the line itself: the server only names the side of the
/// first turn. Without a known way out there is no angle.
void addExitAngles(List<RouteStep> steps, List<LatLng> points, List<double> cumulative) {
  if (points.length < 2) return;
  double heading(double from, double to) => bearingDegrees(
    pointAlong(points, cumulative, from.clamp(0, cumulative.last)),
    pointAlong(points, cumulative, to.clamp(0, cumulative.last)),
  );
  for (var i = 0; i + 1 < steps.length; i++) {
    final a = steps[i], b = steps[i + 1];
    if (!_in.contains(a.maneuver.type) || !_out.contains(b.maneuver.type)) continue;
    // Close to the circle the lanes bend: measured a little away from it.
    if (a.alongRoute < 15 || cumulative.last - b.alongRoute < 15) continue;
    final angle = turnAngle(
      heading(a.alongRoute - 45, a.alongRoute - 10),
      heading(b.alongRoute + 10, b.alongRoute + 45),
    );
    steps[i] = a.withExitAngle(angle);
    steps[i + 1] = b.withExitAngle(angle);
  }
}

/// From heading [before] to heading [after] in degrees, right is positive.
double turnAngle(double before, double after) => (after - before + 540) % 360 - 180;
