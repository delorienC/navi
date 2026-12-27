import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/side_roads.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/offline/roads.dart';
import 'package:navi/services/way_store.dart';

const _m = 1 / 111195.0;

/// [north] and [east] metres from a corner of the test map.
LatLng _p(double north, double east) => LatLng(50.0005 + north * _m, 10.0005 + east * _m / 0.6428);

int _id = 0;
RawWay _way(List<(double, double)> pts, [Map<String, String> tags = const {}]) =>
    RawWay(++_id, [for (final (n, e) in pts) _p(n, e)], {'highway': 'residential', ...tags});

void main() {
  // The route: 2000 m straight north, junctions wherever a road begins.
  final route = [for (var n = 0.0; n <= 2000; n += 100) _p(n, 0)];
  final cumulative = cumulativeDistances(route);
  final street = _way([for (var n = 0.0; n <= 2000; n += 100) (n, 0)]);

  List<SideRoad> find(List<RawWay> ways, {double from = 50, double to = 1900}) => SideRoads.find(
    set: RoadSet()..addRaw([street, ...ways], SideRoads.passable),
    route: route,
    cumulative: cumulative,
    from: from,
    to: to,
  );

  const round = [(200.0, 0.0), (200.0, 150.0), (600.0, 150.0), (600.0, 0.0)];

  test('a road that meets the route again farther on is another way, a dead end is none', () {
    final found = find([
      _way(round),
      _way([(400, 0), (400, -120), (450, -200)]),
    ]);
    expect(found, hasLength(1));
    expect(found.single.along, closeTo(200, 2));
    expect(cumulativeDistances(found.single.line).last, closeTo(SideRoads.drawn, 1));
  });

  test('a long dead end is none, however far it leads away', () {
    expect(
      find([
        _way([(400, 0), (400, 300), (400, 3000)]),
      ]),
      isEmpty,
    );
    expect(
      find([
        _way([(400, 0), (400, 900), (900, 900), (900, 1500), (400, 1500), (400, 900)]), // an estate with one way in
      ]),
      isEmpty,
    );
  });

  test('a road that only leads back behind the junction, or round the block, is none', () {
    expect(
      find([
        _way([(800, 0), (800, 150), (300, 150), (300, 0)]),
      ], from: 700),
      isEmpty,
    );
    expect(
      find([
        _way([(800, 0), (800, 100), (900, 100), (900, 0)]),
      ]),
      isEmpty,
    );
  });

  test('a one-way street that is the only way on is none', () {
    expect(
      find([
        _way([(200, 0), (200, 150)]),
        _way([(600, 0), (600, 150), (200, 150)], {'oneway': 'yes'}), // comes towards the car
      ]),
      isEmpty,
    );
    expect(
      find([
        _way(round, {'oneway': 'yes'}),
      ]).map((s) => s.along.round()),
      [200],
    );
    expect(
      find([
        _way(round, {'oneway': '-1'}),
      ]),
      isEmpty,
    );
  });

  test('a detour far longer than the way it replaces is none', () {
    expect(
      find([
        _way([(200, 0), (200, 900), (600, 900), (600, 0)]),
      ]),
      isEmpty,
    );
  });

  test('a road from which going back to the junction is the faster way on is none', () {
    final detour = _way([(800, 0), (800, 150), (800, 400), (1500, 400), (1500, 0)]);
    expect(find([detour]), hasLength(1));
    // The same with a short way back to the junction.
    final back = _way([(800, 150), (700, 150), (700, 0)]);
    expect(find([detour, back], from: 750), isEmpty);
  });

  test('turning round onto the other carriageway is none', () {
    expect(
      find([
        _way([(800, 0), (800, -20)]),
        _way([(1500, -20), (800, -20), (650, -20)], {'oneway': 'yes'}),
        _way([(650, -20), (650, -150), (1800, -150), (1800, 0)]),
      ], from: 700),
      isEmpty,
    );
  });

  test('a way that reaches the destination from another side counts', () {
    expect(
      find([
        _way([(1500, 0), (1500, 200), (2000, 200), (2000, 10)]),
      ]),
      hasLength(1),
    );
  });

  test('the lane beside the route is no other way', () {
    expect(
      find([
        _way([(200, 0), (220, 15), (780, 15), (800, 0)]),
      ]),
      isEmpty,
    );
  });

  test('no line into a yard, a track, a private road or one for residents only', () {
    for (final tags in const [
      {'highway': 'service'},
      {'highway': 'track'},
      {'highway': 'living_street'},
      {'access': 'private'},
      {'motor_vehicle': 'no'},
      {'motor_vehicle': 'destination'},
    ]) {
      expect(find([_way(round, tags)]), isEmpty, reason: '$tags');
    }
  });

  test('where turning into it is forbidden there is no line', () {
    final way = _way(round);
    final set = RoadSet()..addRaw([street, way], SideRoads.passable);
    final at = _p(200, 0);
    set.rules[pointKey((at.latitude * 1e5).round(), (at.longitude * 1e5).round())] = [
      (from: street.id, to: way.id, only: false),
    ];
    expect(SideRoads.find(set: set, route: route, cumulative: cumulative, from: 50, to: 1900), isEmpty);
  });

  test('a bridge over the route is no junction', () {
    expect(
      find([
        _way([(300, -900), (300, -100), (300, 1), (300, 100), (300, 900)]),
      ]),
      isEmpty,
    );
  });

  test('where the known roads end there is no line: never a guess', () {
    expect(
      find([
        _way([(800, 0), (800, 1200)]),
      ]),
      isEmpty,
    );
  });

  test('only what lies between the car and the reach', () {
    expect(find([_way(round)], from: 250), isEmpty);
    expect(find([_way(round)], to: 150), isEmpty);
  });
}
