import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/models.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/in_isolate.dart';
import 'package:navi/services/offline/graph.dart';
import 'package:navi/services/offline/roads.dart';
import 'package:navi/services/offline/route_cost.dart';
import 'package:navi/services/offline/search.dart';
import 'package:navi/services/offline/way_tree.dart';
import 'package:navi/services/moon.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/road_data/road_packs.dart';
import 'package:navi/services/road_pack.dart';
import 'package:navi/services/route_boxes.dart';
import 'package:navi/services/scenery.dart';
import 'package:navi/services/way_store.dart';

import 'support/pack_writer.dart';
import 'support/scenery_writer.dart';

/// Streets like a chess board, of mixed classes and some one way.
List<TestWay> _town(int size, math.Random dice) => [
  for (var i = 0; i < size; i++)
    for (final north in [true, false])
      for (var k = 0; k + 1 < size; k++)
        TestWay(
          1 + i * 1000 + (north ? 0 : 500) + k,
          north ? [(k * 200, i * 200), ((k + 1) * 200, i * 200)] : [(i * 200, k * 200), (i * 200, (k + 1) * 200)],
          tags: {
            'highway': const ['primary', 'secondary', 'residential', 'tertiary'][dice.nextInt(4)],
            if (dice.nextInt(6) == 0) 'oneway': 'yes',
          },
        ),
];

double _cost(Graph g, List<int> path) {
  var sum = 0.0;
  for (var i = 0; i < path.length; i++) {
    sum += g.time(path[i]) + (i == 0 ? 0 : turnCost(g, path[i - 1], path[i]));
  }
  return sum;
}

void main() {
  test('a tree gives the same ways as a search for every place', () {
    final dice = math.Random(5);
    final set = RoadSet()
      ..addRaw([
        for (final w in _town(12, dice)) RawWay(w.id, [for (final p in w.points) at(p.$1, p.$2)], w.tags),
      ], (_) => true);
    int key(num n, num e) => pointKey((at(n, e).latitude * 1e5).round(), (at(n, e).longitude * 1e5).round());
    final g = Graph(set, at(0, 0).latitude), nodes = g.build([key(0, 0), key(2200, 2200)]);
    final first = g.out[nodes.first], goal = nodes.last;
    final over = {for (var i = 0; i < 40; i++) dice.nextInt(g.edgeCount)}
      ..removeWhere((e) => !g.out[g.tail(e)].contains(e));
    final tree = WayTree(g, first, goal, over, FastestCost(g));
    var compared = 0;
    for (final edge in over) {
      // The best way that arrives before the edge and may turn into it.
      double? best;
      for (final p in g.into(g.tail(edge))) {
        if (!g.after(p).contains(edge)) continue;
        final there = first.contains(p) ? [p] : search(g, first, g.tail(p));
        if (there == null || (!first.contains(p) && !g.after(there.last).contains(p))) continue;
        final on = g.head(edge) == goal ? <int>[] : search(g, g.after(edge), goal);
        if (on == null) continue;
        final cost = _cost(g, [...there, if (!first.contains(p)) p, edge, ...on]);
        if (best == null || cost < best) best = cost;
      }
      final way = tree.by(edge);
      if (way == null || best == null) continue;
      compared++;
      expect(way.$1[way.$2], edge);
      expect(g.head(way.$1.last), goal);
      expect(first, contains(way.$1.first));
      for (var i = 1; i < way.$1.length; i++) {
        expect(g.after(way.$1[i - 1]), contains(way.$1[i]));
      }
      expect(_cost(g, way.$1), lessThanOrEqualTo(best + 1e-6));
    }
    expect(compared, greaterThan(20));
  });

  test('roads are cut where they meet and at their ends, also in the middle of one', () {
    final set = RoadSet()
      ..addRaw([
        RawWay(1, [at(0, 0), at(500, 0), at(1000, 0), at(1500, 0)], const {'highway': 'primary'}),
        RawWay(2, [at(1000, 0), at(1000, 500)], const {'highway': 'primary'}),
      ], (_) => true);
    final g = Graph(set, at(0, 0).latitude);
    g.build([pointKey((at(0, 0).latitude * 1e5).round(), (at(0, 0).longitude * 1e5).round())]);
    expect(g.out, hasLength(4));
    expect(g.edgeCount, 6);
    expect([for (final o in g.out) o.length]..sort(), [1, 1, 1, 3]);
  });

  test('the place on a route is the same as from a look at every point', () {
    final dice = math.Random(3);
    var n = 0.0, e = 0.0;
    final points = [for (var i = 0; i < 900; i++) at(n += dice.nextInt(80) - 20, e += dice.nextInt(90) - 45)];
    final cumulative = cumulativeDistances(points);
    final route = RouteResult(
      points: points,
      steps: const [],
      distance: cumulative.last,
      duration: 1,
      mode: TravelMode.car,
      cumulative: cumulative,
    );
    final boxes = RouteBoxes(route);
    for (var i = 0; i < 300; i++) {
      final p = at(dice.nextInt(28000) - 1000, dice.nextInt(6000) - 3000);
      final a = boxes.project(p), b = projectOnLine(p, points, cumulative);
      expect((a.along, a.offset), (b.along, b.offset));
    }
  });

  group('with files', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('navi_fast'));
    tearDown(() => tmp.deleteSync(recursive: true));
    const straight = TestWay(1, [(0, 0), (6000, 0)], tags: {'highway': 'primary'});

    test('a longer way that is hardly nicer is no outing', () {
      // Vineyards all the way; the loop only passes some castles more.
      const road = TestWay(1, [(0, 0), (1000, 0), (5000, 0), (6000, 0)], tags: {'highway': 'secondary'});
      const loop = TestWay(2, [(1000, 0), (1000, 900), (5000, 900), (5000, 0)], tags: {'highway': 'secondary'});
      writePack('${tmp.path}/a.pack', const [road, loop]);
      final r = OfflineRouter.calculateWishes(
        ['${tmp.path}/a.pack'],
        WishJob(
          [at(0, 0), at(6000, 0)],
          const [RouteWish.outing],
          start: DateTime.utc(2026, 6, 21, 11),
          scenery: sceneryBytes(
            land: [for (var e = 0; e <= 1000; e += 100) ...landAlong(at(0, e), at(6000, e), Land.vineyard)],
            sights: [
              for (final (n, e) in [(300, 100), (300, -300), (5800, 100), (5800, -300)])
                Sight(SightKind.castle, at(n, e), 'Burg $n $e'),
              for (final n in [1300, 2400, 3500, 4600]) Sight(SightKind.castle, at(n, 1050), 'Weit $n'),
            ],
          ),
        ),
      );
      expect(r, isEmpty);
    });

    test('all options from one reading of the roads: the plain ones first', () {
      const river = TestWay(2, [(0, 0), (0, 600), (6000, 600), (6000, 0)], tags: {'highway': 'secondary'});
      writePack('${tmp.path}/a.pack', const [straight, river]);
      final given = <List<RouteResult>>[];
      OfflineRouter.calculateWishes(
        ['${tmp.path}/a.pack'],
        WishJob(
          [at(0, 0), at(6000, 0)],
          const [...RouteWish.plain, ...RouteWish.nice],
          start: DateTime.utc(2026, 6, 21, 11),
          scenery: sceneryBytes(land: landAlong(at(0, 600), at(6000, 600), Land.water)),
        ),
        give: given.add,
      );
      expect(
        [
          for (final g in given) [for (final r in g) r.wishes.single],
        ],
        [
          RouteWish.plain,
          [RouteWish.scenic],
          [RouteWish.outing],
        ],
      );
    });

    test('the options reach the app from their isolate', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const river = TestWay(2, [(0, 0), (0, 600), (6000, 600), (6000, 0)], tags: {'highway': 'secondary'});
      writePack('${tmp.path}/a.pack', const [straight, river]);
      Scenery.override = sceneryBytes(
        land: landAlong(at(0, 600), at(6000, 600), Land.water),
        sights: [for (var n = 0; n <= 6000; n += 500) Sight(SightKind.town, at(n, 600), 'Ort $n')],
      );
      lightClock = () => DateTime.utc(2026, 6, 21, 11);
      addTearDown(() {
        Scenery.override = null;
        lightClock = DateTime.now;
      });
      final given = await OfflineRouter(() async => ['${tmp.path}/a.pack']).options(at(0, 0), at(6000, 0)).toList();
      expect(
        [
          for (final g in given) [for (final r in g) r.wishes.single],
        ],
        [
          RouteWish.plain,
          [RouteWish.scenic],
          [RouteWish.outing],
        ],
      );
    });

    test('a damaged file is left out, the newest that knows a cell is asked', () {
      writePack('${tmp.path}/old', const [straight], date: '2026-01-01');
      writePack('${tmp.path}/new', const [straight], date: '2026-12-01');
      final bytes = File('${tmp.path}/new').readAsBytesSync();
      File('${tmp.path}/bad').writeAsBytesSync([...bytes]..fillRange(12, 20, 0));
      expect(RoadPack.open('${tmp.path}/bad')!.sound, isFalse);
      final packs = RoadPacks.open([
        for (final n in ['bad', 'old', 'new']) '${tmp.path}/$n',
      ])!;
      addTearDown(packs.close);
      final key = '${(at(0, 0).latitude * 100).floor()}_${(at(0, 0).longitude / 0.015).floor()}';
      expect(packs.packFor(key)!.date, '2026-12-01');
    });
  });

  test('a calculation ends when nobody listens any more', () async {
    final all = await inIsolate<int>(() async => _three).toList();
    expect(all, [1, 2, 3]);
    expect(await inIsolate<int>(() async => null).toList(), isEmpty);
    expect(await inIsolate<int>(() async => _fails).toList(), [1]);
    final beats = File('${Directory.systemTemp.createTempSync('navi_iso').path}/beats')..createSync();
    addTearDown(() => beats.parent.deleteSync(recursive: true));
    final it = StreamIterator(inIsolate<int>(() async => _forever(beats.path)));
    expect(await it.moveNext(), isTrue);
    await it.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final then = beats.lengthSync();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(beats.lengthSync(), then);
  });
}

void _three(void Function(int) give) => [1, 2, 3].forEach(give);
void _fails(void Function(int) give) {
  give(1);
  throw StateError('broken');
}

Work<int> _forever(String path) => (give) {
  give(1);
  while (true) {
    File(path).writeAsStringSync('.', mode: FileMode.append);
    sleep(const Duration(milliseconds: 20));
  }
};
