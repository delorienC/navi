import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/route_options.dart';
import 'package:navi/models.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/moon.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/parking.dart';
import 'package:navi/services/scenery.dart';
import 'package:navi/services/sun.dart';
import 'package:navi/texts_scenic.dart';
import 'package:navi/widgets/sights_layer.dart';

import 'support/pack_writer.dart';
import 'support/parking_writer.dart';
import 'support/scenery_writer.dart';

void main() {
  test('the sun over Frankfurt', () {
    const frankfurt = LatLng(50.11, 8.68);
    // 24 December: up 8:23, down 16:28; 21 June: up 5:15, down 21:38 (summer time).
    final down = nextSun(DateTime.utc(2026, 12, 24, 11), DateTime.utc(2026, 12, 24, 20), frankfurt)!;
    expect(down.rise, isFalse);
    expect(down.at.difference(DateTime.utc(2026, 12, 24, 15, 28)).inMinutes.abs(), lessThanOrEqualTo(2));
    expect(sunAt(down.at, frankfurt).azimuth, closeTo(231, 2));
    final up = nextSun(DateTime.utc(2026, 6, 21, 1), DateTime.utc(2026, 6, 21, 8), frankfurt)!;
    expect(up.rise, isTrue);
    expect(up.at.difference(DateTime.utc(2026, 6, 21, 3, 15)).inMinutes.abs(), lessThanOrEqualTo(2));
    expect(nextSun(DateTime.utc(2026, 6, 21, 10), DateTime.utc(2026, 6, 21, 12), frankfurt), isNull);
    expect(isLight(DateTime.utc(2026, 12, 24, 15, 45), frankfurt), isTrue, reason: 'twilight');
    expect(isLight(DateTime.utc(2026, 12, 24, 18), frankfurt), isFalse);
  });

  test('the moon over Frankfurt', () {
    const frankfurt = LatLng(50.11, 8.68);
    // Full on 24 December 2026, high in the evening; new on 12 August (eclipse).
    final full = moonAt(DateTime.utc(2026, 12, 24, 21), frankfurt);
    expect(full.lit, greaterThan(0.97));
    expect(full.height, closeTo(45, 3));
    expect(moonAt(DateTime.utc(2026, 8, 12, 17, 46), frankfurt).lit, lessThan(0.01));
    expect(isMoonlit(DateTime.utc(2026, 12, 24, 21), frankfurt), isTrue);
    expect(isMoonlit(DateTime.utc(2026, 12, 24, 12), frankfurt), isFalse, reason: 'below the horizon');
    expect(isMoonlit(DateTime.utc(2026, 12, 9, 21), frankfurt), isFalse, reason: 'new moon');
  });

  test('where a view opens to, also over north', () {
    expect(view(at(0, 0), from: 200, to: 310).faces(231), isTrue);
    expect(view(at(0, 0), from: 200, to: 310).faces(90), isFalse);
    expect(view(at(0, 0), from: 300, to: 60).faces(10), isTrue);
    expect(view(at(0, 0), from: 0, to: 360).faces(359), isTrue);
    expect(view(at(0, 0)).faces(231), isFalse, reason: 'not known');
  });

  group('routes', () {
    late Directory tmp;
    late String file;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('navi_scenic');
      file = '${tmp.path}/a.pack';
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    // The main road straight on; a country road by the river beside it.
    const straight = TestWay(1, [(0, 0), (6000, 0)], tags: {'highway': 'primary'});
    TestWay river(double aside, {double far = 6000}) =>
        TestWay(2, [(0, 0), (0, aside), (far, aside), (far, 0)], tags: const {'highway': 'secondary'});
    final noon = DateTime.utc(2026, 6, 21, 11), night = DateTime.utc(2026, 6, 21, 23);

    RouteResult? ask(
      List<TestWay> ways, {
      List<(LatLng, Land)> land = const [],
      List<Sight> sights = const [],
      DateTime? start,
      List<Parking> parking = const [],
    }) {
      writePack(file, ways);
      return OfflineRouter.calculateWishes(
        [file],
        WishJob(
          [at(0, 0), at(6000, 0)],
          const [RouteWish.outing],
          scenery: sceneryBytes(land: land, sights: sights),
          parking: parkingBytes(parking),
          start: start ?? noon,
        ),
      ).firstOrNull;
    }

    double fastest() => OfflineRouter.calculateWishes([
      file,
    ], WishJob([at(0, 0), at(6000, 0)], const [RouteWish.fastest])).single.duration;
    bool passes(RouteResult r, num n, num e) => projectOnLine(at(n, e), r.points, r.cumulative).offset < 30;

    test('along the water, with what comes on the way', () {
      final r = ask(
        [straight, river(600)],
        land: landAlong(at(0, 600), at(6000, 600), Land.water),
        sights: [Sight(SightKind.castle, at(3000, 800), 'Burg Test')],
      )!;
      expect(passes(r, 3000, 600), isTrue);
      expect(r.wishes, {RouteWish.outing});
      expect(r.scenes!.lands, {NiceLand.water});
      expect(r.scenes!.sights.single.name, 'Burg Test');
      expect(r.scenes!.sights.single.along, closeTo(3600, 100));
      expect(ScenicTexts.line(r.scenes!), '1 Burg · am Wasser');
      expect(r.duration, lessThanOrEqualTo(fastest() * 2));
    });

    test('the fastest is the scenic one itself, by a river with castles', () {
      final r = ask(
        [straight],
        land: landAlong(at(0, 0), at(6000, 0), Land.water),
        sights: [
          for (final n in [1000, 3000, 5000]) Sight(SightKind.castle, at(n, 200), 'Burg $n'),
        ],
      )!;
      expect(r.scenes!.sights, hasLength(3));
      expect(ask([straight], land: landAlong(at(0, 0), at(6000, 0), Land.water)), isNull, reason: 'nothing to see');
    });

    test('a castle on the other bank is seen from the road, one behind a hill is not', () {
      List<(LatLng, Land)> cells(double from, double to, Land kind) => [
        for (var e = from; e <= to; e += 50) ...landAlong(at(0, e), at(6000, e), kind),
      ];
      final sights = [Sight(SightKind.castle, at(3000, 1100), 'Burg Drüben')];
      final water = cells(0, 100, Land.vineyard) + cells(150, 700, Land.water);
      SightOnWay? castle(List<(LatLng, Land)> land) => ask(
        [straight, river(-600)],
        land: [...landAlong(at(0, -600), at(6000, -600), Land.vineyard), ...land],
        sights: sights,
      )?.scenes?.sights.where((s) => s.name == 'Burg Drüben').firstOrNull;
      expect(
        ask(
          [straight],
          land: water,
          sights: [
            ...sights,
            for (final n in [1000, 5000]) Sight(SightKind.castle, at(n, -200), 'Burg $n'),
          ],
        )!.scenes!.sights.where((s) => s.across).map((s) => (s.name, s.right, s.stop)),
        [('Burg Drüben', true, SightStop.pass)],
      );
      expect(castle(cells(0, 700, Land.forest)), isNull);
    });

    test('also close by it is the other bank', () {
      final land = [for (var e = 0; e <= 300; e += 50) ...landAlong(at(0, e), at(6000, e), Land.water)];
      final r = ask(
        [straight],
        land: land,
        sights: [
          for (final n in [1000, 3000, 5000]) Sight(SightKind.castle, at(n, 390), 'Burg $n'),
        ],
      )!;
      expect(r.scenes!.sights.every((s) => s.across && s.stop == SightStop.pass), isTrue);
    });

    test('a castle between the road and the hill is not on the other bank, though its cell is water', () {
      final land = [for (var e = -400; e <= 150; e += 50) ...landAlong(at(0, e), at(6000, e), Land.water)];
      final r = ask(
        [straight],
        land: land,
        sights: [
          for (final n in [1000, 3000, 5000]) Sight(SightKind.castle, at(n, 170), 'Burg $n'),
        ],
      )!;
      expect(r.scenes!.sights.any((s) => s.across), isFalse);
    });

    test('where one can stop: drive by, halt, park and walk, or not known', () {
      final land = [
        ...landAlong(at(0, 600), at(6000, 600), Land.vineyard),
        ...landAlong(at(0, 950), at(6000, 950), Land.forest),
      ];
      final r = ask(
        [straight, river(600)],
        land: land,
        sights: [
          Sight(SightKind.castle, at(1000, 640), 'Am Weg'),
          Sight(SightKind.castle, at(2000, 960), 'Im Wald'),
          view(at(3000, 640), name: 'Mit Platz'),
          view(at(5000, 560), name: 'Ohne alles'),
        ],
        parking: [
          Parking(ParkingKind.open, at(2300, 600)),
          Parking(ParkingKind.open, at(3050, 620)),
          Parking(ParkingKind.motorbike, at(5000, 600)),
        ],
      )!;
      expect(
        {for (final s in r.scenes!.sights) s.name: (s.right, s.stop)},
        {
          'Am Weg': (true, SightStop.pass),
          'Im Wald': (true, SightStop.walk),
          'Mit Platz': (true, SightStop.halt),
          'Ohne alles': (false, null),
        },
      );
    });

    test('never more than twice as long as the fastest', () {
      expect(ask([straight, river(4000)], land: landAlong(at(0, 4000), at(6000, 4000), Land.water)), isNull);
    });

    test('nothing nicer: no scenic route', () {
      expect(ask([straight, river(600)], land: landAlong(at(0, 600), at(6000, 600), Land.industry)), isNull);
    });

    test('in the dark the view does not count, an old town does', () {
      final land = landAlong(at(0, 600), at(6000, 600), Land.water);
      expect(
        ask(
          [straight, river(600)],
          land: land,
          sights: [view(at(3000, 600), name: 'Blick')],
          start: night,
        ),
        isNull,
      );
      final sights = [
        for (var n = 0; n <= 6000; n += 500) Sight(SightKind.town, at(n, 600), n == 3000 ? 'Altenau' : 'Ort $n'),
      ];
      final r = ask([straight, river(600)], land: land, sights: sights, start: night)!;
      expect(r.scenes!.night, isTrue);
      expect(ScenicTexts.line(r.scenes!), 'Bei Nacht durch Ort 0 und Ort 500');
    });

    test('by bright moonlight the view counts as by day', () {
      final r = ask(
        [straight, river(600)],
        land: landAlong(at(0, 600), at(6000, 600), Land.water),
        sights: [view(at(3000, 600), name: 'Blick')],
        start: DateTime.utc(2026, 12, 24, 21),
      )!;
      expect(r.scenes!.night, isFalse);
      expect(ScenicTexts.line(r.scenes!), 'Bei Mondlicht: 1 Aussichtspunkt · am Wasser');
    });

    test('sunset: by a viewpoint that looks there, in time', () {
      // The sun goes down there at about 19:33 UTC in the north-west.
      final down = nextSun(DateTime.utc(2026, 6, 21, 17), DateTime.utc(2026, 6, 21, 22), at(3000, 0))!;
      final sights = [
        view(at(3000, 600), name: 'Westblick', from: 270, to: 350),
        view(at(3000, -600), name: 'Ostblick', from: 45, to: 135),
      ];
      const east = TestWay(3, [(0, 0), (0, -600), (6000, -600), (6000, 0)], tags: {'highway': 'secondary'});
      RouteResult? leaving(int minutes) => ask(
        [straight, river(600), east],
        land: const [],
        sights: sights,
        start: down.at.subtract(Duration(minutes: minutes)),
      );
      final r = leaving(12)!;
      expect(r.scenes!.sun!.view.name, 'Westblick');
      expect(r.scenes!.sun!.rise, isFalse);
      expect(passes(r, 3000, 600), isTrue);
      expect(ScenicTexts.line(r.scenes!), startsWith('Sonnenuntergang · Westblick, gegen '));
      expect(leaving(60)?.scenes?.sun, isNull, reason: 'an hour too early');
      expect(leaving(1)?.scenes?.sun, isNull, reason: 'the sun is gone before the car is there');
    });

    // The fastest runs by the river for the first half: nice in parts itself.
    test('nicer than a fastest that is nice in parts, and also a tour past places beside it', () {
      final water = [
        ...landAlong(at(0, 0), at(3000, 0), Land.water),
        ...landAlong(at(0, 600), at(6000, 600), Land.water),
      ];
      final r = ask([straight, river(600)], land: water)!;
      expect(passes(r, 4500, 600), isTrue);
    });

    test('past monuments and castles off the way, if the time allows it, never there and back', () {
      const main = TestWay(1, [(0, 0), (2000, 0), (3000, 0), (4000, 0), (6000, 0)], tags: {'highway': 'primary'});
      const loop = TestWay(3, [(2000, 0), (2000, 500), (4000, 500), (4000, 0)], tags: {'highway': 'secondary'});
      const dead = TestWay(3, [(3000, 0), (3000, 500)], tags: {'highway': 'secondary'});
      final sights = [
        Sight(SightKind.monument, at(2100, 550), 'Säule'),
        Sight(SightKind.castle, at(3950, 550), 'Burg Ost'),
        Sight(SightKind.monument, at(3000, 2050), 'Zu weit'),
        Sight(SightKind.castle, at(3000, 550), 'Burg Mitte'),
      ];
      final r = ask([main, loop], sights: sights)!;
      expect(passes(r, 3000, 500), isTrue);
      expect(ScenicTexts.line(r.scenes!), '2 Burgen · 1 Denkmal');
      expect(ask([main, dead], sights: sights), isNull);
    });

    test('a start in a yard behind a gate: the way begins on the next road', () {
      writePack(file, [
        straight,
        const TestWay(7, [(1000, 40), (1000, 90), (1100, 90)], tags: {'highway': 'residential'}),
      ]);
      final r = OfflineRouter.calculateWishes([file], WishJob([at(1000, 80), at(6000, 0)], const [RouteWish.fastest]));
      expect(r.single.distance, closeTo(5000, 100));
      // Also a destination there.
      final there = OfflineRouter.calculateWishes([
        file,
      ], WishJob([at(6000, 0), at(1000, 80)], const [RouteWish.fastest]));
      expect(there.single.distance, closeTo(5000, 100));
    });

    test('it is one more route, unless it is one of the others', () {
      final r = ask([straight, river(600)], land: landAlong(at(0, 600), at(6000, 600), Land.water))!;
      final fast = OfflineRouter.calculateWishes([
        file,
      ], WishJob([at(0, 0), at(6000, 0)], const [RouteWish.fastest])).single;
      final all = withNice([fast.copyWith(duration: fast.duration * 1.2)], r, fast);
      expect(all, hasLength(2));
      expect(all.last.duration, closeTo(r.duration * 1.2, 1));
      expect(all.last.scenes, isNotNull);
      expect(
        withNice([fast], fast.copyWith(scenes: r.scenes), fast),
        hasLength(2),
        reason: 'the fastest itself: its card tells what comes',
      );
      // Also the economical one: it still says what comes on the way.
      final both = withNice(
        [
          fast.copyWith(wishes: {RouteWish.economical}),
        ],
        fast.copyWith(wishes: {RouteWish.outing}, scenes: r.scenes),
        fast,
      );
      expect(both.last.wishes, {RouteWish.outing});
      expect(both.last.scenes, isNotNull);
    });
  });

  test('after leaving it the way leads back to the scenic route, not to the fastest', () {
    final tmp = Directory.systemTemp.createTempSync('navi_scenic');
    addTearDown(() => tmp.deleteSync(recursive: true));
    writePack('${tmp.path}/a.pack', const [
      TestWay(1, [(0, 0), (3000, 0)], tags: {'highway': 'primary'}),
      TestWay(4, [(3000, 0), (6000, 0)], tags: {'highway': 'primary'}),
      TestWay(2, [(0, 0), (0, 600), (3000, 600)], tags: {'highway': 'secondary'}),
      TestWay(3, [(3000, 600), (6000, 600), (6000, 0)], tags: {'highway': 'secondary'}),
      TestWay(5, [(3000, 0), (3000, 600)], tags: {'highway': 'secondary'}),
    ]);
    List<RouteResult> ask(List<LatLng> keep) => OfflineRouter.calculateWishes(
      ['${tmp.path}/a.pack'],
      WishJob(
        [at(1000, 0), at(6000, 0)],
        const [RouteWish.outing],
        heading: 0,
        scenery: sceneryBytes(),
        start: DateTime.utc(2026, 6, 21, 11),
        keep: keep,
      ),
    );
    final r = ask([at(0, 600), at(3000, 600), at(6000, 600), at(6000, 0)]).single;
    expect(projectOnLine(at(4500, 600), r.points, r.cumulative).offset, lessThan(20));
    expect(r.scenes, isNotNull);
    expect(ask(const []), isEmpty, reason: 'nothing to see here');
  });

  test('a motorway beside it, many times faster, does not win after leaving the scenic route', () {
    final tmp = Directory.systemTemp.createTempSync('navi_scenic');
    addTearDown(() => tmp.deleteSync(recursive: true));
    writePack('${tmp.path}/a.pack', const [
      TestWay(3, [(-300, 0), (0, 0)], tags: {'highway': 'residential'}),
      TestWay(4, [(6000, 0), (6300, 0)], tags: {'highway': 'residential'}),
      TestWay(1, [(0, 0), (6000, 0)], tags: {'highway': 'motorway', 'maxspeed': '130'}),
      TestWay(2, [(0, 0), (0, 600), (6000, 600), (6000, 0)], tags: {'highway': 'residential', 'maxspeed': '30'}),
    ]);
    final r = OfflineRouter.calculateWishes(
      ['${tmp.path}/a.pack'],
      WishJob(
        [at(-200, 0), at(6200, 0)],
        const [RouteWish.outing],
        scenery: sceneryBytes(),
        start: DateTime.utc(2026, 6, 21, 11),
        keep: [at(0, 300), at(0, 600), at(6000, 600), at(6000, 0)],
      ),
    ).single;
    expect(projectOnLine(at(3000, 600), r.points, r.cumulative).offset, lessThan(20));
  });

  test('signs for the map: spread over the way, monuments first', () {
    SightOnWay sight(double km, [SightKind kind = SightKind.castle, String? name]) =>
        SightOnWay(kind: kind, name: name ?? '$km', at: at(km * 10, 0), along: km * 1000);
    final scenes = RouteScenes(
      sights: [
        for (var i = 0; i < 8; i++) sight(i / 10),
        sight(1, SightKind.monument, 'Denkmal'),
        sight(20),
        sight(35, SightKind.view, ''),
        sight(48),
        sight(50),
      ],
    );
    expect([for (final s in scenes.forMap()) s.name], ['Denkmal', '20.0', '', '48.0', '0.0']);
    expect([for (final s in scenes.forMap(from: 30000)) s.name], ['', '48.0', '50.0']);
  });

  test('signs that would lie on each other: only the first', () {
    SightOnWay sight(String name, double lon) =>
        SightOnWay(kind: SightKind.castle, name: name, at: LatLng(50, lon), along: 0);
    final shown = SightsLayer.apart([sight('A', 1), sight('B', 31), sight('C', 40)], (p) => Offset(p.longitude, 0));
    expect([for (final s in shown) s.name], ['A', 'C']);
  });

  test('texts', () {
    SightOnWay sight(SightKind kind, String name) => SightOnWay(kind: kind, name: name, at: at(0, 0), along: 0);
    final castle = sight(SightKind.castle, 'Burg Eppstein');
    expect(ScenicTexts.line(RouteScenes(sights: [castle])), 'Unterwegs: Burg Eppstein');
    expect(
      ScenicTexts.line(
        RouteScenes(
          sights: [castle, castle, sight(SightKind.view, '')],
          lands: const {NiceLand.forest, NiceLand.vineyards},
        ),
      ),
      '1 Aussichtspunkt · 2 Burgen · Wald · Weinberge',
    );
    expect(ScenicTexts.line(RouteScenes(sights: [castle], moonlit: true)), 'Bei Mondlicht: Burg Eppstein');
    expect(
      ScenicTexts.line(RouteScenes(sights: [sight(SightKind.town, 'Bingen')], moonlit: true)),
      'Bei Nacht durch Bingen',
    );
    final time = DateTime(2026, 12, 24, 16, 27);
    expect(
      ScenicTexts.line(RouteScenes(sun: (rise: false, at: time, view: sight(SightKind.view, '')))),
      'Sonnenuntergang am Aussichtspunkt, gegen 16:27',
    );
    expect(
      ScenicTexts.line(
        RouteScenes(sun: (rise: true, at: time, view: sight(SightKind.view, 'Ein viel zu langer Name für die Karte'))),
      ),
      'Sonnenaufgang am Aussichtspunkt, gegen 16:27',
    );
    expect(
      ScenicTexts.semantics(
        RouteScenes(sights: [castle]),
        const {RouteWish.outing, RouteWish.scenic},
        time: '5 Minuten',
        way: '3 Kilometer',
        chosen: true,
      ),
      'Schönste Route und Ausflug, 5 Minuten, 3 Kilometer, Unterwegs: Burg Eppstein. Geschätzt. Ausgewählt.',
    );
    expect(
      ScenicTexts.semantics(
        RouteScenes(sights: [castle, castle]),
        const {RouteWish.scenic},
        time: '5 Minuten',
        way: '3 Kilometer',
        chosen: false,
      ),
      'Schönste Route, 5 Minuten, 3 Kilometer, 2 Burgen. Geschätzt. Tippen zum Auswählen.',
    );
  });
}
