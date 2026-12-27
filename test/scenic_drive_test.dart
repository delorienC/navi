import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/mode_routes.dart';
import 'package:navi/logic/route_options.dart';
import 'package:navi/models.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/parking.dart';
import 'package:navi/services/scenery.dart';
import 'package:navi/services/sun.dart';
import 'package:navi/texts_scenic.dart';

import 'support/pack_writer.dart';
import 'support/parking_writer.dart';
import 'support/scenery_writer.dart';

/// The scenic drive: over land, with what is seen from the car. The outing,
/// which also leads to places to walk to, has its tests in scenic_route_test.
void main() {
  late Directory tmp;
  late String file;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('navi_drive');
    file = '${tmp.path}/a.pack';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  const straight = TestWay(1, [(0, 0), (6000, 0)], tags: {'highway': 'primary'});
  TestWay beside(int id, double aside, {String highway = 'secondary'}) =>
      TestWay(id, [(0, 0), (0, aside), (6000, aside), (6000, 0)], tags: {'highway': highway});
  List<(LatLng, Land)> along(double aside, Land land) => [
    for (var e = aside - 150; e <= aside + 150; e += 50) ...landAlong(at(0, e), at(6000, e), land),
  ];
  final noon = DateTime.utc(2026, 6, 21, 11);

  RouteResult? ask(
    List<TestWay> ways, {
    RouteWish wish = RouteWish.scenic,
    List<(LatLng, Land)> land = const [],
    List<Sight> sights = const [],
    List<Parking> parking = const [],
    DateTime? start,
  }) {
    writePack(file, ways);
    return OfflineRouter.calculateWishes(
      [file],
      WishJob(
        [at(0, 0), at(6000, 0)],
        [wish],
        scenery: sceneryBytes(land: land, sights: sights),
        parking: parkingBytes(parking),
        start: start ?? noon,
      ),
    ).firstOrNull;
  }

  bool passes(RouteResult r, num n, num e) => projectOnLine(at(n, e), r.points, r.cumulative).offset < 30;

  test('only what is seen from the car, and views where it can halt', () {
    final land = [...along(600, Land.vineyard), ...landAlong(at(0, 950), at(6000, 950), Land.forest)];
    final sights = [
      Sight(SightKind.castle, at(1000, 640), 'Am Weg'),
      Sight(SightKind.castle, at(2000, 960), 'Im Wald'),
      Sight(SightKind.town, at(2500, 620), 'Altstadt'),
      view(at(3000, 640), name: 'Mit Platz'),
      view(at(5000, 560), name: 'Ohne Platz'),
    ];
    final parking = [Parking(ParkingKind.open, at(2300, 600)), Parking(ParkingKind.open, at(3050, 620))];
    List<String> names(RouteWish wish) => [
      for (final s in ask(
        [straight, beside(2, 600)],
        wish: wish,
        land: land,
        sights: sights,
        parking: parking,
      )!.scenes!.sights)
        s.name,
    ];
    expect(names(RouteWish.scenic), ['Am Weg', 'Mit Platz']);
    expect(names(RouteWish.outing), ['Am Weg', 'Im Wald', 'Altstadt', 'Mit Platz', 'Ohne Platz']);
  });

  test('over land instead of through the towns, also without a sight', () {
    final towns = along(0, Land.built);
    final r = ask([straight, beside(2, 600)], land: towns)!;
    expect(passes(r, 3000, 600), isTrue);
    expect(r.scenes!.country, isTrue);
    expect(ScenicTexts.line(r.scenes!), 'Landstraßen, wenig Ortschaften');
  });

  test('half of a nice way through towns is worse than plain country all the way', () {
    final half = [
      for (var e = -150; e <= 150; e += 50) ...[
        ...landAlong(at(0, e), at(3000, e), Land.vineyard),
        ...landAlong(at(3000, e), at(6000, e), Land.built),
      ],
    ];
    expect(passes(ask([straight, beside(2, 600)], land: half)!, 3000, 600), isTrue);
  });

  test('a country road rather than the motorway, whatever lies beside that', () {
    final r = ask([beside(1, 1500, highway: 'motorway'), beside(2, -300)], land: along(1500, Land.vineyard))!;
    expect(passes(r, 3000, -300), isTrue);
    expect(ScenicTexts.line(r.scenes!), startsWith('Landstraßen'));
  });

  test('in the dark there is nothing to see', () {
    final ways = [straight, beside(2, 600)], land = along(0, Land.built);
    expect(ask(ways, land: land, start: DateTime.utc(2026, 6, 21, 23)), isNull);
  });

  test('the sun is seen only from a view where the car can halt', () {
    final down = nextSun(DateTime.utc(2026, 6, 21, 17), DateTime.utc(2026, 6, 21, 22), at(3000, 0))!;
    RouteResult? leaving(List<Parking> parking) => ask(
      [straight, beside(2, 600)],
      sights: [view(at(3000, 620), name: 'Westblick', from: 270, to: 350)],
      parking: parking,
      start: down.at.subtract(const Duration(minutes: 12)),
    );
    final r = leaving([Parking(ParkingKind.open, at(3050, 620))])!;
    expect(ScenicTexts.line(r.scenes!), startsWith('Sonnenuntergang · Westblick, gegen '));
    expect(leaving(const [])?.scenes?.sun, isNull);
  });

  group('beside the other routes', () {
    late RouteResult fast, nice, tour;
    setUp(() {
      final water = [...along(600, Land.vineyard)];
      nice = ask([straight, beside(2, 600)], land: water)!;
      tour = nice.copyWith(
        wishes: {RouteWish.outing},
        scenes: const RouteScenes(lands: {NiceLand.forest}),
      );
      fast = OfflineRouter.calculateWishes([file], WishJob([at(0, 0), at(6000, 0)], const [RouteWish.fastest])).single;
    });

    test('the same way is one route with both names, told by the outing', () {
      final all = withNice(withNice([fast], nice, fast), tour, fast);
      expect(all, hasLength(2));
      expect(all.last.wishes, {RouteWish.scenic, RouteWish.outing});
      expect(all.last.scenes!.lands, {NiceLand.forest});
    });

    test('the one chosen stays chosen when the outing comes', () {
      final set = ModeRoutes()
        ..routes = [fast]
        ..lookForNice();
      set.niceDone(RouteWish.scenic, nice, fastest: fast, dark: false);
      set
        ..selected = 1
        ..wish = RouteWish.scenic;
      expect(set.nice(RouteWish.outing), ScenicSearch.running);
      set.niceDone(RouteWish.outing, tour, fastest: fast, dark: false);
      expect(set.routes[set.selected].wishes, containsAll(RouteWish.nice));
      expect(set.wish, RouteWish.outing, reason: 'the list is that of the outing');
      set.stop();
      expect(set.nice(RouteWish.outing), ScenicSearch.found);
    });

    test('a search that is stopped shows nothing, one without a route says so', () {
      final set = ModeRoutes()
        ..routes = [fast]
        ..lookForNice();
      set.niceDone(RouteWish.scenic, null, fastest: fast, dark: true);
      set.stop();
      expect([for (final w in RouteWish.nice) set.nice(w)], [ScenicSearch.noneInTheDark, ScenicSearch.off]);
      expect(set.routes, hasLength(1));
    });
  });
}
