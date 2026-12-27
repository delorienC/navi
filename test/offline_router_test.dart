import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';

import 'support/pack_writer.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('navi_route'));
  tearDown(() => tmp.deleteSync(recursive: true));

  RouteResult? route(
    List<TestWay> ways,
    LatLng from,
    LatLng to, {
    double? heading,
    List<LatLng> via = const [],
    List<(int, int, bool, (num, num))> rules = const [],
    List<(num, num)> closed = const [],
  }) {
    writePack('${tmp.path}/a.pack', ways, rules: rules, closed: closed);
    return OfflineRouter.calculate(['${tmp.path}/a.pack'], [from, ...via, to], heading, 60).route;
  }

  /// Does the route pass within 5 m of the place?
  bool passes(RouteResult r, num n, num e) => projectOnLine(at(n, e), r.points, r.cumulative).offset < 5;
  List<String> types(RouteResult r) => [for (final s in r.steps) s.maneuver.type];

  // A square: west side and north side are fast, the diagonal is a slow street.
  const fast = TestWay(1, [(0, 0), (1000, 0), (1000, 1000)], tags: {'highway': 'primary'}, name: 'Schnell');
  const slow = TestWay(2, [(0, 0), (500, 500), (1000, 1000)], tags: {'highway': 'living_street'}, name: 'Kurz');

  test('takes the fastest way, not the shortest, with depart and arrive', () {
    final r = route(const [fast, slow], at(0, 0), at(1000, 1000))!;
    expect(passes(r, 1000, 0), isTrue);
    expect(r.distance, closeTo(2000, 15));
    expect(types(r), ['depart', 'arrive']); // one road, its bend is nothing to say
    expect(r.steps.first.name, 'Schnell');
    expect(r.duration, closeTo(2000 / (68 * 0.91 / 3.6), 5));
    expect(r.offline, isTrue);
    expect(r.mode, TravelMode.car);
    expect(r.points.length, r.cumulative.length);
  });

  // A grid: A goes north, B leaves it to the east at 500 m, C is the way round.
  const a = TestWay(10, [(0, 0), (500, 0)], name: 'A-Weg');
  const on = TestWay(11, [(500, 0), (1000, 0)], name: 'A-Weg');
  const east = TestWay(12, [(500, 0), (500, 250), (500, 500)], name: 'B-Weg');
  const round = TestWay(13, [(1000, 0), (1000, 500), (500, 500)], name: 'C-Weg');

  test('a turn is announced with its side and road, driving straight on is not', () {
    final r = route(const [a, on, east, round], at(0, 0), at(500, 500))!;
    expect(types(r), ['depart', 'turn', 'arrive']);
    expect(r.steps[1].maneuver.modifier, 'right');
    expect(r.steps[1].name, 'B-Weg');
    expect(r.steps[1].alongRoute, closeTo(500, 5));
    expect(r.steps[0].distance, closeTo(500, 5));
    expect(types(route(const [a, on, east], at(0, 0), at(1000, 0))!), ['depart', 'arrive']);
  });

  test('keeps turn rules: no turning and only straight on', () {
    for (final rule in const [(10, 12, false, (500, 0)), (10, 11, true, (500, 0))]) {
      final r = route(const [a, on, east, round], at(0, 0), at(500, 500), rules: [rule])!;
      expect(passes(r, 1000, 500), isTrue, reason: '$rule');
    }
  });

  test('does not drive through a closed point, a private road or against a one-way', () {
    final shut = route(const [a, on, east, round], at(0, 0), at(500, 500), closed: [(500, 250)])!;
    expect(passes(shut, 1000, 500), isTrue);
    for (final tags in const [
      {'highway': 'secondary', 'access': 'private'},
      {'highway': 'secondary', 'oneway': '-1'},
      {'highway': 'footway'},
    ]) {
      final b = TestWay(12, east.points, tags: tags);
      final r = route([a, on, b, round], at(0, 0), at(500, 500))!;
      expect(passes(r, 1000, 500), isTrue, reason: '$tags');
    }
  });

  test('goes on in the driving direction of the car, and turns only where it must', () {
    // A block: the start is on its south side, the goal west of the start.
    const block = TestWay(1, [(0, 0), (0, 600), (300, 600), (300, 0), (0, 0)]);
    final ahead = route(const [block], at(0, 300), at(0, 100), heading: 90)!;
    expect(passes(ahead, 300, 300), isTrue);
    final back = route(const [block], at(0, 300), at(0, 100), heading: 270)!;
    expect(back.distance, closeTo(200, 5));
    // A dead end ahead: the car turns at its end.
    final dead = route(
      const [
        TestWay(1, [(0, 0), (0, 600)]),
      ],
      at(0, 300),
      at(0, 100),
      heading: 90,
    )!;
    expect(dead.distance, closeTo(800, 8));
    expect((dead.steps[1].maneuver.type, dead.steps[1].maneuver.modifier), ('turn', 'uturn'));
  });

  test('drives over the stop in between', () {
    final r = route(const [a, on, east, round], at(0, 0), at(500, 500), via: [at(1000, 250)])!;
    expect(passes(r, 1000, 250), isTrue);
    expect(types(r).where((t) => t == 'arrive'), hasLength(1));
  });

  test('goes round a place to avoid; with no other way it leads past it', () {
    RouteResult run(List<TestWay> ways) {
      writePack('${tmp.path}/a.pack', ways);
      return OfflineRouter.calculate(
        ['${tmp.path}/a.pack'],
        [at(0, 0), at(500, 500)],
        null,
        60,
        avoid: [at(500, 250)],
      ).route!;
    }

    expect(passes(run(const [a, on, east, round]), 1000, 500), isTrue);
    expect(passes(run(const [a, on, east]), 500, 250), isTrue);
  });

  test("counts the driver's own limits in the time, in their direction and hours", () {
    // Two equal ways round a block; the north one has a low own limit.
    const ways = [
      TestWay(1, [(0, 0), (500, 0), (500, 1000), (0, 1000)]),
      TestWay(2, [(0, 0), (-520, 0), (-520, 1000), (0, 1000)]),
    ];
    OwnTrail trail(List<LatLng> path, {TimeWindow? window}) => OwnTrail(
      sign: 10,
      kmh: 10,
      roadClass: RoadClass.rural,
      from: path.first,
      to: path.last,
      startedAt: DateTime(2026),
      endedAt: DateTime(2026),
      path: path,
      window: window,
    );
    final east = [for (var e = 0; e <= 1000; e += 100) at(500, e)];
    RouteResult run(List<OwnTrail> trails) {
      writePack('${tmp.path}/a.pack', ways);
      return OfflineRouter.calculate(['${tmp.path}/a.pack'], [at(0, 0), at(0, 1000)], null, 60, trails: trails).route!;
    }

    expect(passes(run(const []), 500, 500), isTrue);
    expect(passes(run([trail(east)]), -520, 500), isTrue);
    expect(passes(run([trail(east.reversed.toList())]), 500, 500), isTrue); // the other direction
    final hour = DateTime.now().hour;
    final later = TimeWindow((hour + 2) % 24 * 60, (hour + 3) % 24 * 60);
    expect(passes(run([trail(east, window: later)]), 500, 500), isTrue);
  });

  test('reads the own limits for the calculation from where it is told', () async {
    writePack('${tmp.path}/a.pack', const [fast]);
    final path = [at(0, 0), at(1000, 0)];
    final slowly = OwnTrail(
      sign: 10,
      kmh: 10,
      roadClass: RoadClass.rural,
      from: path.first,
      to: path.last,
      startedAt: DateTime(2026),
      endedAt: DateTime(2026),
      path: path,
    );
    final router = OfflineRouter(() async => ['${tmp.path}/a.pack'], trails: () async => [slowly]);
    final answer = await router.route(at(0, 0), at(1000, 1000));
    expect(answer.route!.duration, greaterThan(400));
  });

  test('counts the exits of a roundabout', () {
    const circle = {'highway': 'secondary', 'junction': 'roundabout'};
    // Counter-clockwise: south (in), east, north, west.
    const ways = [
      TestWay(1, [(-500, 0), (-30, 0)], name: 'Süd'),
      TestWay(2, [(-30, 0), (0, 30)], tags: circle),
      TestWay(3, [(0, 30), (30, 0)], tags: circle),
      TestWay(4, [(30, 0), (0, -30)], tags: circle),
      TestWay(5, [(0, -30), (-30, 0)], tags: circle),
      TestWay(6, [(0, 30), (0, 500)], name: 'Ost'),
      TestWay(7, [(30, 0), (500, 0)], name: 'Nord'),
      TestWay(8, [(0, -30), (0, -500)], name: 'West'),
    ];
    final r = route(ways, at(-500, 0), at(0, -500))!;
    expect(types(r), ['depart', 'roundabout', 'arrive']);
    expect((r.steps[1].maneuver.exit, r.steps[1].maneuver.modifier, r.steps[1].name), (3, 'left', 'West'));
    expect(route(ways, at(-500, 0), at(0, 500))!.steps[1].maneuver.exit, 1);
  });

  test('names leaving and joining the motorway', () {
    const m = {'highway': 'motorway'}, link = {'highway': 'motorway_link'};
    const ways = [
      TestWay(1, [(-2000, 0), (0, 0)], tags: m, ref: 'A 9'),
      TestWay(2, [(0, 0), (2000, 0)], tags: m, ref: 'A 9'),
      TestWay(3, [(0, 0), (150, 40), (300, 150)], tags: link),
      TestWay(4, [(300, 150), (300, 900)], name: 'Landstraße'),
      TestWay(5, [(-900, 900), (-400, 150), (-300, 40), (-150, 0)], tags: link),
    ];
    final off = route(ways, at(-1000, 0), at(300, 900))!;
    expect(types(off), ['depart', 'off ramp', 'arrive']); // no junction at the end of the ramp
    expect(off.steps[1].maneuver.modifier, 'slight right');
    expect(off.steps[1].name, 'Landstraße');
    // The ramp that joins has to meet the motorway at a junction.
    final joining = [
      const TestWay(1, [(-2000, 0), (-150, 0)], tags: m, ref: 'A 9'),
      const TestWay(6, [(-150, 0), (0, 0)], tags: m, ref: 'A 9'),
      ...ways.skip(1).take(3),
      const TestWay(5, [(-900, 900), (-400, 150), (-300, 40), (-150, 0)], tags: link),
    ];
    final joined = route(joining, at(-900, 900), at(2000, 0))!;
    expect(types(joined), ['depart', 'merge', 'arrive']);
    expect(joined.steps[1].ref, 'A 9');
  });

  test('says on which side the destination lies', () {
    final r = route(
      const [
        TestWay(1, [(0, 0), (1000, 0)]),
      ],
      at(0, 0),
      at(800, 30),
    )!;
    expect(r.steps.last.maneuver.modifier, 'right');
    expect(r.distance, closeTo(800, 5));
  });

  test('a place outside the file is said to be outside; no road there is no route', () {
    writePack('${tmp.path}/a.pack', const [fast]);
    final far = OfflineRouter.calculate(['${tmp.path}/a.pack'], [at(0, 0), const LatLng(52, 13)], null, 60);
    expect((far.route, far.outside), (null, true));
    final lonely = OfflineRouter.calculate(['${tmp.path}/a.pack'], [at(0, 0), at(-4000, -3000)], null, 60);
    expect((lonely.route, lonely.outside), (null, false));
  });

  test('calculates in its own isolate from the path of the file', () async {
    writePack('${tmp.path}/a.pack', const [fast]);
    final answer = await OfflineRouter(() async => ['${tmp.path}/a.pack']).route(at(0, 0), at(1000, 1000));
    expect(answer.route!.distance, closeTo(2000, 15));
    final none = await OfflineRouter(() async => []).route(at(0, 0), at(1000, 1000));
    expect((none.route, none.outside), (null, false));
  });
}
