import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/side_roads.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/speed_way.dart';
import 'package:navi/services/way_cells.dart';

const _m = 1 / 111195.0;

/// [north] and [east] metres from a corner of the test map.
LatLng _p(double north, double east) => LatLng(50.0005 + north * _m, 10.0005 + east * _m / 0.6428);

int _id = 0;
SpeedWay _way(List<(double, double)> pts, [Map<String, String> tags = const {}]) =>
    SpeedWay.fromTags(++_id, [for (final (n, e) in pts) _p(n, e)], {'highway': 'residential', ...tags});

void main() {
  // The route: 1000 m straight north. Junctions at 200, 400, 600 and 800.
  final route = [for (var n = 0.0; n <= 1000; n += 100) _p(n, 0)];
  final cumulative = cumulativeDistances(route);
  final street = _way([for (var n = 0.0; n <= 1000; n += 100) (n, 0)]);
  final everywhere = WayCells.around(_p(500, 0), 3000);

  List<SideRoad> find(List<SpeedWay> ways, {Set<String>? cells, double from = 50, double to = 900}) => SideRoads.find(
      ways: [street, ...ways], cells: cells ?? everywhere, route: route, cumulative: cumulative, from: from, to: to);

  test('a road round the block is a way round, a dead end is none', () {
    final round = _way([(200, 0), (200, 150), (600, 150), (600, 0)]);
    final deadEnd = _way([(400, 0), (400, -120), (450, -200)]);
    final found = find([round, deadEnd]);
    expect(found, hasLength(1));
    expect(found.single.along, closeTo(200, 2));
    expect(found.single.line[1], _p(200, 150));
    expect(cumulativeDistances(found.single.line).last, closeTo(SideRoads.drawn, 1));
  });

  test('a road that only leads back behind the junction is none', () {
    expect(find([_way([(800, 0), (800, 150), (300, 150), (300, 0)])], from: 700), isEmpty);
  });

  test('a large dead end with streets inside stays a dead end; a road that leads far away does not', () {
    final estate = [
      _way([(400, 0), (400, 100), (500, 100), (500, 300), (400, 300), (400, 100)]),
      _way([(500, 300), (600, 300)]),
    ];
    expect(find(estate), isEmpty);
    expect(find([_way([(400, 0), (400, 300), (400, 800)])]), hasLength(1));
  });

  test('no line against a one-way street, into a yard, a track or a private road', () {
    const round = [(200.0, 0.0), (200.0, 150.0), (600.0, 150.0), (600.0, 0.0)];
    expect(find([_way(round, {'oneway': 'yes'})]).map((s) => s.along.round()), [200]);
    expect(find([_way(round, {'oneway': '-1'})]), isEmpty); // coming back only leads behind the junction
    expect(find([_way(round, {'highway': 'service'})]), isEmpty);
    expect(find([_way(round, {'highway': 'track'})]), isEmpty);
    expect(find([_way(round, {'access': 'private'})]), isEmpty);
    expect(find([_way(round, {'motor_vehicle': 'no'})]), isEmpty);
  });

  test('a bridge over the route is no junction', () {
    expect(find([_way([(300, -900), (300, -100), (300, 1), (300, 100), (300, 900)])]), isEmpty);
  });

  test('where the roads are not known, only one that surely leads on gets a line', () {
    final here = {WayCells.keyOf(_p(400, 0).latitude, _p(400, 0).longitude)};
    // The known part ends about 320 m east and 1050 m north of the start.
    expect(find([_way([(900, 0), (1100, 40)])], cells: here), isEmpty); // unknown after 200 m
    expect(find([_way([(800, 0), (800, 200), (800, 280)])], cells: here), isEmpty); // known: a dead end
    expect(find([_way([(800, 0), (800, 200), (800, 400)])], cells: here), hasLength(1));
  });

  test('only what lies between the car and the reach', () {
    final round = _way([(200, 0), (200, 150), (600, 150), (600, 0)]);
    expect(find([round], from: 250), isEmpty);
    expect(find([round], to: 150), isEmpty);
  });
}
