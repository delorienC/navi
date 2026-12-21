import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/speed_way.dart';

RouteStep step(String? ref, double along) => RouteStep(
    maneuver: const Maneuver(type: 'turn', location: LatLng(50, 10)),
    name: 'Weg',
    ref: ref,
    distance: 100,
    duration: 10,
    alongRoute: along);

void main() {
  group('from OSM tags', () {
    test('motorway and its links are motorway', () {
      expect(roadClassFromTags({'highway': 'motorway'}), RoadClass.motorway);
      expect(roadClassFromTags({'highway': 'motorway_link', 'maxspeed': '50'}), RoadClass.motorway);
    });

    test('DE:urban in either tag is urban', () {
      expect(roadClassFromTags({'highway': 'primary', 'maxspeed': 'DE:urban'}), RoadClass.urban);
      expect(roadClassFromTags({'highway': 'secondary', 'zone:traffic': 'DE:urban'}),
          RoadClass.urban);
    });

    test('a known limit up to 50 is urban, above 50 is rural', () {
      expect(roadClassFromTags({'highway': 'tertiary', 'maxspeed': '30'}), RoadClass.urban);
      expect(roadClassFromTags({'highway': 'tertiary', 'maxspeed:forward': '50'}), RoadClass.urban);
      expect(roadClassFromTags({'highway': 'tertiary', 'maxspeed': '70'}), RoadClass.rural);
    });

    test('built-up road types are urban, an untagged main road is rural', () {
      expect(roadClassFromTags({'highway': 'residential'}), RoadClass.urban);
      expect(roadClassFromTags({'highway': 'primary'}), RoadClass.rural);
    });

    test('a way keeps its class', () {
      final way = SpeedWay.fromTags(
          1, const [LatLng(50, 10), LatLng(50.001, 10)], {'highway': 'motorway'});
      expect(way.roadClass, RoadClass.motorway);
    });
  });

  group('from the route steps', () {
    final steps = [step('A 8', 0), step('B 2', 1000), step(null, 2000)];

    test('a road number with A is a motorway', () {
      expect(roadClassFromSteps(steps, 500), RoadClass.motorway);
    });

    test('other numbers, no number and no steps are rural', () {
      expect(roadClassFromSteps(steps, 1500), RoadClass.rural);
      expect(roadClassFromSteps(steps, 2500), RoadClass.rural);
      expect(roadClassFromSteps(const [], 0), RoadClass.rural);
    });

    test('a step counts from its start along the route', () {
      expect(roadClassFromSteps(steps, 990), RoadClass.motorway);
      expect(roadClassFromSteps(steps, 1010), RoadClass.rural);
    });
  });
}
