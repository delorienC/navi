import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/driven_way.dart';
import 'package:navi/logic/reroute_rules.dart';
import 'package:navi/logic/rerouter.dart';
import 'package:navi/logic/route_options.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/osm_points.dart';
import 'package:navi/services/route_lights.dart';
import 'package:navi/services/routing_service.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/wish_phone.dart';

RouteResult _line(List<LatLng> points, {double speed = 10, Set<RouteWish> wishes = const {}, int? lights}) {
  final cum = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: cum.last,
    duration: cum.last / speed,
    mode: TravelMode.car,
    cumulative: cum,
    wishes: wishes,
    lights: lights,
  );
}

void main() {
  late Directory tmp;
  late String file;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('navi_wish');
    file = '${tmp.path}/a.pack';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  bool passes(RouteResult r, num n, num e) => projectOnLine(at(n, e), r.points, r.cumulative).offset < 5;
  RouteResult ask(
    RouteWish w,
    List<TestWay> ways, {
    List<(num, num)> lights = const [],
    List<List<LatLng>> refused = const [],
  }) {
    writePack(file, ways);
    return OfflineRouter.calculateWishes(
      [file],
      WishJob(
        [at(0, 0), at(3000, 0)],
        [w],
        refused: refused,
        lights: [
          for (final (n, e) in lights) ...[(at(n, e).latitude * 1e5).round(), (at(n, e).longitude * 1e5).round()],
        ],
      ),
    ).single;
  }

  // Straight through the town, or 400 m aside on the big road.
  const street = TestWay(1, [(0, 0), (1000, 0), (2000, 0), (3000, 0)], tags: {'highway': 'residential'});
  const big = TestWay(2, [(0, 0), (0, 400), (3000, 400), (3000, 0)], tags: {'highway': 'primary'});
  // As the street, but of the same class as the big road.
  const middle = TestWay(3, [(0, 0), (1000, 0), (2000, 0), (3000, 0)], tags: {'highway': 'primary'});

  test('the fastest takes the big road, the shortest the street', () {
    expect(passes(ask(RouteWish.fastest, const [street, big]), 1500, 400), isTrue);
    final short = ask(RouteWish.shortest, const [street, big]);
    expect(passes(short, 1500, 0), isTrue);
    expect(short.distance, closeTo(3000, 20));
    expect(short.wishes, {RouteWish.shortest});
  });

  test('the shortest does not cut through a yard', () {
    const yard = TestWay(4, [(0, 0), (3000, 0)], tags: {'highway': 'service'});
    expect(passes(ask(RouteWish.shortest, const [yard, big]), 1500, 400), isTrue);
  });

  test('the easy and the economical keep off the lights, the fastest does not', () {
    const lights = [(500, 0), (1000, 0), (1500, 0), (2000, 0), (2500, 0)];
    const beside = TestWay(2, [(0, 0), (0, 150), (3000, 150), (3000, 0)], tags: {'highway': 'primary'});
    const ways = [middle, beside];
    final fast = ask(RouteWish.fastest, ways, lights: lights);
    expect(passes(fast, 1500, 0), isTrue);
    expect(fast.lights, 5);
    for (final w in [RouteWish.easy, RouteWish.economical]) {
      final r = ask(w, ways, lights: lights);
      expect(passes(r, 1500, 150), isTrue, reason: '$w');
      expect(r.lights, 0);
      expect(passes(ask(w, ways), 1500, 0), isTrue, reason: '$w without lights: straight on');
    }
    expect(ask(RouteWish.easy, ways).lights, isNull, reason: 'not counted is not "none"');
  });

  test('the easy keeps off a winding road', () {
    final winding = TestWay(
      5,
      [for (var i = 0; i <= 60; i++) (i * 50, i.isEven ? 0 : 20)],
      tags: {'highway': 'primary'},
    );
    expect(passes(ask(RouteWish.fastest, [winding, big]), 1500, 0), isTrue);
    expect(passes(ask(RouteWish.easy, [winding, big]), 1500, 400), isTrue);
  });

  test('a refused way is left out, in its direction only, and taken if there is no other', () {
    final there = [at(0, 0), at(3000, 0)];
    expect(passes(ask(RouteWish.fastest, const [middle, big]), 1500, 0), isTrue);
    expect(passes(ask(RouteWish.fastest, const [middle, big], refused: [there]), 1500, 400), isTrue);
    expect(passes(ask(RouteWish.fastest, const [middle, big], refused: [there.reversed.toList()]), 1500, 0), isTrue);
    expect(passes(ask(RouteWish.fastest, const [middle], refused: [there]), 1500, 0), isTrue);
  });

  test('every junction of a town counts, though each piece of road has lights', () {
    // Side roads cut the road into pieces; at every one lights before and behind.
    final ways = [
      const TestWay(1, [(0, 0), (300, 0), (600, 0), (900, 0), (1200, 0), (3000, 0)], tags: {'highway': 'primary'}),
      for (final (i, n) in const [300, 600, 900, 1200].indexed)
        TestWay(10 + i, [(n, 0), (n, 400)], tags: const {'highway': 'residential'}),
    ];
    final lights = [
      for (final n in const [300, 600, 900, 1200]) ...[(n - 15, 0), (n + 15, 0), (n, 8)],
    ];
    expect(ask(RouteWish.fastest, ways, lights: lights).lights, 4);
  });

  test('lights close behind each other are not one all along the street', () {
    expect(junctionsAt([0, 30, 60, 90, 120, 150]), 3);
    expect(junctionsAt([700, 100, 130, 160]), 3);
    expect(junctionsAt([]), 0);
  });

  test('the lights on a route of the server are counted, one junction once', () async {
    final places = [at(500, 0), at(530, 0), at(1500, 2), at(2000, 60)];
    // One square after the other, as tool/build_points.py writes them.
    final squares = <int, List<int>>{};
    for (final p in places) {
      final lat = (p.latitude * 1e5).round(), lon = (p.longitude * 1e5).round();
      (squares[lat ~/ 1000 * 2000 + lon ~/ 1000] ??= []).add(lat % 1000 * 1000 + lon % 1000);
    }
    List<int> varint(int n) => n < 128 ? [n] : [n & 127 | 128, ...varint(n >> 7)];
    final bytes = [...'NAVIPNT1'.codeUnits, squares.length, 0, 0, 0];
    var last = 0;
    final keys = squares.keys.toList()..sort();
    for (final k in keys) {
      bytes.addAll([...varint(k - last), ...varint(squares[k]!.length)]);
      last = k;
    }
    for (final k in keys) {
      for (final v in squares[k]!) {
        bytes.addAll([v & 255, v >> 8 & 255, v >> 16]);
      }
    }
    final points = OsmPoints(open: () async => ByteData.sublistView(Uint8List.fromList(bytes)));
    final route = _line([at(0, 0), at(3000, 0)]);
    expect(lightsAlong(route, points), isNull);
    await points.load();
    expect(lightsAlong(route, points), 2);
  });

  group('the routes to choose from', () {
    final a = [at(0, 0), at(3000, 0)], b = [at(0, 0), at(0, 400), at(3000, 400), at(3000, 0)];
    test('equal ways become one with several names', () {
      final first = _line(a, speed: 14);
      final out = mergeOptions(first, [
        _line(a, wishes: {RouteWish.fastest}, lights: 2),
        _line(a, wishes: {RouteWish.shortest}, lights: 2),
        _line(b, wishes: {RouteWish.easy}, lights: 0),
        _line(b, wishes: {RouteWish.economical}, lights: 0),
      ]);
      expect(
        [for (final r in out) r.wishes],
        [
          {RouteWish.fastest, RouteWish.shortest},
          {RouteWish.easy, RouteWish.economical},
        ],
      );
      expect(out.first.points, first.points);
      expect([for (final r in out) r.lights], [2, 0]);
      // The phone counts slower than the server: its times are brought to scale.
      expect(out.last.duration, closeTo(out.last.distance / 14, 1));
    });

    test('the server has no names: the fastest and the shortest get theirs', () {
      final out = nameRoutes([_line(b), _line(a, speed: 5)]);
      expect(
        [for (final r in out) r.wishes],
        [
          {RouteWish.fastest},
          {RouteWish.shortest},
        ],
      );
    });
  });

  group('driving on another way', () {
    // The valley road north; the driver turned east onto the hill road, which
    // also leads to the goal, but longer.
    const ways = [
      TestWay(1, [(0, 0), (1000, 0)]),
      TestWay(2, [(1000, 0), (4000, 0)]),
      TestWay(3, [(1000, 0), (1000, 1500)]),
      TestWay(4, [(1000, 1500), (1000, 3400), (4000, 3400), (4000, 0)]),
      TestWay(5, [(1000, 1500), (900, 1500), (900, 1600), (1000, 1600)]), // a place to turn
    ];
    late DrivenWay driven;
    late RouteResult old;
    setUp(() {
      writePack(file, ways);
      driven = DrivenWay();
      old = _line([at(0, 0), at(1000, 0), at(4000, 0)]);
      for (var n = 0; n <= 1000; n += 25) {
        driven.add(at(n, 0));
      }
      driven.left(old, 1000);
      for (var e = 25; e <= 1700; e += 25) {
        driven.add(at(1000, e));
      }
    });

    Future<List<RouteResult>> reroute({
      RouteWish wish = RouteWish.fastest,
      required WishPhone phone,
      bool serverOn = false,
    }) async {
      // The server only knows the way back.
      final answer = serverOn
          ? [at(1000, 1700), at(1000, 3400), at(4000, 3400), at(4000, 0)]
          : [at(1000, 1700), at(1000, 0), at(4000, 0)];
      final service = RoutingService(
        localRouter: phone,
        client: MockClient(
          (_) async => jsonResponse({
            'code': 'Ok',
            'routes': [
              {
                'distance': 4700,
                'duration': 300,
                'geometry': {
                  'coordinates': [
                    for (final p in answer) [p.longitude, p.latitude],
                  ],
                },
                'legs': [
                  {'steps': <Object>[]},
                ],
              },
            ],
          }),
        ),
      );
      final got = await Rerouter(service, () => DateTime(2026)).attempt(
        from: at(1000, 1700),
        to: at(4000, 0),
        mode: TravelMode.car,
        heading: 90,
        onStart: () {},
        announce: () {},
        rules: RerouteRules(old: old, leaveAlong: 1000, heading: 90, driven: driven, wish: wish),
      );
      return got.routes!;
    }

    test('the way back is known as such, going on is not', () {
      expect(driven.backOn(_line([at(1000, 1700), at(1000, 0), at(4000, 0)])), greaterThan(1000));
      expect(driven.leftOn(_line([at(1000, 1700), at(1000, 0), at(4000, 0)])), greaterThan(1000));
      expect(driven.backOn(_line([at(1000, 1700), at(1000, 3400), at(4000, 3400)])), 0);
    });

    test('a stop beside the route refuses nothing yet', () {
      final d = DrivenWay()
        ..add(at(1000, 0))
        ..left(old, 1000);
      for (var e = 25; e <= 200; e += 25) {
        d.add(at(1000, e));
      }
      expect(d.leftOn(_line([at(1000, 0), at(4000, 0)])), 0);
    });

    test('a route that leads back is replaced by the phone with one that goes on', () async {
      final phone = WishPhone(file);
      final r = (await reroute(phone: phone)).first;
      expect(phone.asked, isNotEmpty);
      expect(driven.backOn(r), 0);
      expect(passes(r, 1000, 3400), isTrue);
    });

    test('the chosen wish is asked for again', () async {
      final phone = WishPhone(file);
      final r = (await reroute(wish: RouteWish.shortest, phone: phone, serverOn: true)).first;
      expect(phone.asked, [
        [RouteWish.shortest],
      ]);
      expect(r.wishes, {RouteWish.shortest});
    });

    test('a scenic route and an outing are kept for the rest of the way', () async {
      for (final wish in RouteWish.values) {
        final phone = WishPhone(file);
        await reroute(wish: wish, phone: phone, serverOn: true);
        expect(phone.kept, wish.isNice ? isNotEmpty : isEmpty, reason: wish.name);
      }
    });

    test('a fine route of the server is taken without the phone', () async {
      final phone = WishPhone(file);
      await reroute(phone: phone, serverOn: true);
      expect(phone.asked, isEmpty);
    });
  });
}
