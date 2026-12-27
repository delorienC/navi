import '../models.dart';
import 'speed_limit.dart';

/// The kind of road for the speed limit signs.
enum RoadClass { urban, rural, motorway }

final RegExp _motorwayRef = RegExp(r'^A\s?\d');

/// Road class from OSM tags: motorway tags are motorway, `DE:urban`, a
/// built-up road type or a known limit up to 50 km/h is urban, all else rural.
RoadClass roadClassFromTags(Map<String, String> tags) {
  final highway = tags['highway'];
  if (highway == 'motorway' || highway == 'motorway_link') return RoadClass.motorway;
  if (tags['maxspeed'] == 'DE:urban' || tags['zone:traffic'] == 'DE:urban') {
    return RoadClass.urban;
  }
  if (highway == 'residential' || highway == 'living_street') return RoadClass.urban;
  for (final key in ['maxspeed', 'maxspeed:forward', 'maxspeed:backward']) {
    final limit = parseMaxSpeed(tags[key]);
    if (limit.kind == SpeedLimitKind.value && limit.kmh! <= 50) return RoadClass.urban;
  }
  return RoadClass.rural;
}

/// Fallback without OSM data: a road number "A 8" of the route step being
/// driven is a motorway. Null if the step tells nothing.
RoadClass? roadClassFromSteps(List<RouteStep> steps, double along) {
  RouteStep? current;
  for (final s in steps) {
    if (s.alongRoute <= along + 5) current = s;
  }
  final ref = current?.ref?.trim();
  return ref != null && _motorwayRef.hasMatch(ref) ? RoadClass.motorway : null;
}

/// Last resort: guess from the own speed. Below 60 km/h it is a town, else a
/// rural road. Once guessed, it only changes below 55 or from 65 km/h on, so
/// the row of signs does not flicker.
RoadClass guessRoadClass(double kmh, RoadClass? previous) {
  if (previous == RoadClass.urban) return kmh >= 65 ? RoadClass.rural : RoadClass.urban;
  if (previous == RoadClass.rural) return kmh < 55 ? RoadClass.urban : RoadClass.rural;
  return kmh < 60 ? RoadClass.urban : RoadClass.rural;
}
