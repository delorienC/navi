import 'dart:math' as math;

import '../route_scenes.dart';
import 'info_clock.dart';

/// The key of a sight for the [InfoClock]: each is told once per drive.
String sightKey(SightOnWay s) => 'sight ${s.along.round()} ${s.name}';

/// The sight to tell about while driving: with a name, known how to see it,
/// and close ahead at [speed] (m/s). Not yet told, see [infos].
SightOnWay? nextSight(RouteScenes? scenes, double along, double speed, InfoClock infos) {
  final near = math.max(500.0, speed * 20);
  for (final s in scenes?.sights ?? const <SightOnWay>[]) {
    final ahead = s.along - along;
    if (ahead > near) break; // in the order of the route
    if (ahead <= 0 || s.name.isEmpty || s.stop == null) continue;
    if (infos.wants(sightKey(s), holds: true)) return s;
  }
  return null;
}
