import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/side_roads.dart';
import 'package:navi/logic/side_way.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/offline/roads.dart';
import 'package:navi/services/way_store.dart';

const _m = 1 / 111195.0;
LatLng _p(double north, double east) => LatLng(50.0005 + north * _m, 10.0005 + east * _m / 0.6428);

void main() {
  // The route: 2000 m north, then right. The side road leaves it at 200 m to
  // the right and comes back at 600 m.
  final line = [for (var n = 0.0; n <= 2000; n += 100) _p(n, 0), _p(2000, 500)];
  final cumulative = cumulativeDistances(line);
  RouteStep step(String type, String? side, double along, double distance) => RouteStep(
    maneuver: Maneuver(type: type, modifier: side, location: _p(along, 0)),
    name: type,
    distance: distance,
    duration: distance / 10,
    alongRoute: along,
  );
  final route = RouteResult(
    points: line,
    cumulative: cumulative,
    distance: 2500,
    duration: 250,
    mode: TravelMode.car,
    wishes: const {RouteWish.easy},
    steps: [step('depart', null, 0, 2000), step('turn', 'right', 2000, 500), step('arrive', null, 2500, 0)],
  );
  final set = RoadSet()
    ..addRaw([
      RawWay(1, line, const {'highway': 'residential', 'name': 'Hauptweg'}),
      RawWay(
        2,
        [_p(200, 0), _p(200, 150), _p(600, 150), _p(600, 0)],
        const {'highway': 'residential', 'name': 'Nebenweg'},
      ),
    ], SideRoads.passable);
  final found = SideRoads.find(set: set, route: route.points, cumulative: cumulative, from: 50, to: 1500);

  test('the way on is known whole: over the side road and then the rest of the route', () {
    final side = found.firstWhere((s) => (s.along - 200).abs() < 3);
    final way = sideWayOf(side, route);
    // 150 + 400 + 150 m instead of 400 m
    expect(way.lineLength, closeTo(2500 - 200 + 300, 5));
    expect(distanceMeters(way.points.first, _p(200, 0)), lessThan(2));
    expect(distanceMeters(way.points.last, line.last), lessThan(1));
    expect(way.wishes, route.wishes);
    final said = [for (final s in way.steps) '${s.maneuver.type} ${s.maneuver.modifier}'];
    expect(said.first, startsWith('depart'));
    expect(said.where((s) => s.startsWith('arrive')), hasLength(1));
    expect(said, contains('turn right'), reason: 'back onto the route, and its own turn');
    for (var i = 1; i < way.steps.length; i++) {
      final a = way.steps[i - 1], b = way.steps[i];
      expect(a.alongRoute, lessThan(b.alongRoute));
      expect(a.distance, closeTo(b.alongRoute - a.alongRoute, 6), reason: said[i - 1]);
    }
    expect(way.steps.last.alongRoute, closeTo(way.lineLength, 5));
    // The turn of the route itself lies 500 m before the end still.
    expect(way.lineLength - way.steps[way.steps.length - 2].alongRoute, closeTo(500, 5));
  });

  SideRoad? drive(List<(double, double, double)> fixes) {
    final taken = SideWayTaken();
    for (final (n, e, course) in fixes) {
      final me = _p(n, e), at = projectOnLine(me, route.points, route.cumulative);
      final side = taken.feed(found, route, at.along, me, course);
      if (side != null) return side;
    }
    return null;
  }

  test('turning into it is noticed 25 m after the junction, driving past it never', () {
    expect(drive([(190, 0, 0), (200, 8, 90), (200, 17, 90), (200, 25, 90)])?.along, closeTo(200, 3));
    expect(drive([for (var n = 100.0; n < 900; n += 10) (n, 4, 0)]), isNull);
    // Fixes that jump aside once, or beside the road with the old course.
    expect(drive([(195, 0, 0), (200, 22, 90), (215, 2, 0), (230, 0, 0)]), isNull);
    expect(drive([(195, 18, 0), (205, 20, 0), (215, 22, 0), (225, 22, 0)]), isNull);
    // To the other side, where there is none.
    expect(drive([(200, -10, 270), (200, -20, 270), (200, -30, 270)]), isNull);
  });
}
