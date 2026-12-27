import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/reroute_rules.dart';
import 'package:navi/logic/rerouter.dart';
import 'package:navi/logic/via_ahead.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';

const _m = 1 / 111195.0; // degrees of latitude per metre
final _lonM = _m / 0.6428; // degrees of longitude per metre at 50 degrees

LatLng _p(double north, double east) => LatLng(50 + north * _m, 10 + east * _lonM);

RouteResult _route(List<LatLng> pts, {List<(double, String, String?)> steps = const []}) {
  final cum = cumulativeDistances(pts);
  return RouteResult(
    points: pts,
    steps: [
      RouteStep(
        maneuver: Maneuver(type: 'depart', location: pts.first),
        name: 'A',
        distance: 0,
        duration: 0,
      ),
      for (final s in steps)
        RouteStep(
          maneuver: Maneuver(type: 'turn', modifier: s.$3, location: pointAlong(pts, cum, s.$1)),
          name: s.$2,
          distance: 0,
          duration: 0,
          alongRoute: s.$1,
        ),
      RouteStep(
        maneuver: Maneuver(type: 'arrive', location: pts.last),
        name: '',
        distance: 0,
        duration: 0,
        alongRoute: cum.last,
      ),
    ],
    distance: cum.last,
    duration: cum.last / 14,
    mode: TravelMode.car,
    cumulative: cum,
  );
}

/// The old route: 4 km north. It was left at 1000 m.
final _old = _route([_p(0, 0), _p(4000, 0)]);
RerouteRules _rules({double? heading = 90}) => RerouteRules(old: _old, leaveAlong: 1000, heading: heading);

void main() {
  group('what a new route may not do in its first 2 km', () {
    test('going on in the new direction, then north, is fine', () {
      final r = _route([_p(1000, 0), _p(1000, 1500), _p(4000, 1500)]);
      expect(_rules().accepts(r), isTrue);
    });

    test('starting against the driving direction is not fine', () {
      final r = _route([_p(1000, 0), _p(1000, -1500), _p(4000, -1500)]);
      expect(_rules().accepts(r), isFalse);
    });

    test('a turn round step within 2 km is not fine, later it is', () {
      final pts = [_p(1000, 0), _p(1000, 3500)];
      expect(_rules().accepts(_route(pts, steps: [(300, 'B', 'uturn')])), isFalse);
      expect(_rules().accepts(_route(pts, steps: [(2500, 'B', 'uturn')])), isTrue);
    });

    test('straight back onto the stretch just left is not fine', () {
      // east 200 m, then south, joining the old route at 700 m along
      final r = _route([_p(1000, 0), _p(1000, 200), _p(700, 200), _p(700, 0), _p(4000, 0)]);
      expect(_rules().accepts(r), isFalse);
    });

    test('joining the old route further ahead is fine', () {
      final r = _route([_p(1000, 0), _p(1000, 800), _p(2500, 800), _p(2500, 0), _p(4000, 0)]);
      expect(_rules().accepts(r), isTrue);
    });

    test('without a known direction only the steps and the way back count', () {
      final r = _route([_p(1000, 0), _p(1000, -1500)]);
      expect(_rules(heading: null).accepts(r), isTrue);
    });
  });

  group('the new route is asked for with these rules', () {
    final good = _route([_p(1000, 0), _p(1000, 1500), _p(4000, 1500)]);
    final turnRound = _route([_p(1000, 0), _p(1000, -1500), _p(4000, -1500)]);
    late List<Uri> asked;
    late List<RouteResult> Function(Uri) answer;

    Rerouter rerouter() =>
        Rerouter(_Router((u) => answer(u), asked), () => DateTime(2026), stagger: const Duration(milliseconds: 20));

    Future<List<RouteResult>?> run(Rerouter r, {double? heading = 90}) async {
      final res = await r.attempt(
        from: _p(1000, 0),
        to: _p(4000, 1500),
        mode: TravelMode.car,
        heading: heading,
        onStart: () {},
        announce: () {},
        rules: _rules(heading: heading),
      );
      return res.routes;
    }

    setUp(() => asked = []);

    test('a fine alternative comes first', () async {
      answer = (_) => [turnRound, good];
      final routes = await run(rerouter());
      expect(routes!.first, good);
      expect(asked, hasLength(1));
      expect(asked.single.queryParameters['alternatives'], 'true');
    });

    test('if none is fine, one more try with a stop ahead in the driving direction', () async {
      answer = (u) => u.queryParameters['via'] == '1' ? [good] : [turnRound];
      final routes = await run(rerouter());
      expect(routes!.first, good);
      expect(asked, hasLength(2));
      expect(asked.last.queryParameters['alternatives'], 'false');
      expect(asked.last.queryParameters['bearings'], '90,60');
    });

    test('the stop lies 700 m to 1.5 km ahead in the driving direction', () {
      final stops = ViaAhead.candidates(_p(1000, 0), _p(4000, 1500), 90);
      expect(stops, isNotEmpty);
      final d = distanceMeters(_p(1000, 0), stops.first);
      expect(d, inInclusiveRange(700, 1500));
      expect(angleBetween(bearingDegrees(_p(1000, 0), stops.first), 90), lessThan(2));
    });

    test('the second stop is turned a little towards the goal', () {
      final stops = ViaAhead.candidates(_p(1000, 0), _p(4000, 1500), 90);
      expect(stops, hasLength(2));
      final turned = bearingDegrees(_p(1000, 0), stops.last);
      expect(turned, lessThan(90));
      expect(turned, greaterThan(40));
    });

    test('far from the goal, stops 1.5 km ahead follow: straight, towards the goal, away from it', () {
      final from = _p(1000, 0);
      final stops = ViaAhead.candidates(from, _p(7000, 1500), 90);
      expect(stops, hasLength(5));
      for (final (i, bearing) in [(2, 90), (3, 30), (4, 150)]) {
        expect(distanceMeters(from, stops[i]), closeTo(1500, 20));
        expect(angleBetween(bearingDegrees(from, stops[i]), bearing.toDouble()), lessThan(2));
      }
    });

    test('a way on that only the stops farther ahead find is taken instead of turning round', () async {
      final from = _p(1000, 0), goal = _p(7000, 1500);
      final far = ViaAhead.candidates(from, goal, 90)[3];
      final on = _route([from, far, goal]);
      final back = _route([from, _p(1000, -1500), goal]);
      final r = Rerouter(
        _Router((u) => u.toString().contains('${far.latitude}') ? [on] : [back], asked),
        () => DateTime(2026),
        stagger: const Duration(milliseconds: 1),
      );
      final res = await r.attempt(
        from: from,
        to: goal,
        mode: TravelMode.car,
        heading: 90,
        onStart: () {},
        announce: () {},
        rules: _rules(),
      );
      expect(res.routes!.first, on);
      expect(asked.length, lessThanOrEqualTo(6));
    });

    test('no stop if the goal is near or the direction unknown', () {
      expect(ViaAhead.candidates(_p(1000, 0), _p(1500, 300), 90), isEmpty);
      expect(ViaAhead.candidates(_p(1000, 0), _p(4000, 1500), null), isEmpty);
    });

    test('a way that turns round at the stop does not count', () async {
      final back = _route([_p(1000, 0), _p(1000, 1000), _p(1000, 0), _p(1000, -1500), _p(4000, -1500)]);
      expect(ViaAhead.fits(back, turnRound, _p(1000, 1000)), isFalse);
      expect(ViaAhead.fits(good, turnRound, _p(1000, 1000)), isTrue);
    });

    test('a way with too long a detour does not count', () {
      final far = _route([_p(1000, 0), _p(1000, 1500), _p(20000, 1500)]);
      expect(ViaAhead.fits(far, turnRound, _p(1000, 1000)), isFalse);
    });

    test('the second stop is tried if the first gives nothing, never a third', () async {
      var n = 0;
      final second = ViaAhead.candidates(_p(1000, 0), _p(4000, 1500), 90).last;
      final viaRoute = _route([_p(1000, 0), second, _p(4000, 1500)]);
      answer = (u) => u.queryParameters['via'] == '1' && ++n == 2 ? [viaRoute] : [turnRound];
      final routes = await run(rerouter());
      expect(routes!.first, viaRoute);
      expect(asked, hasLength(3));
      answer = (_) => [turnRound];
      asked.clear();
      await run(rerouter());
      expect(asked, hasLength(3), reason: 'one answer and two stops at most');
    });

    group('the extra requests are staggered, not one after the other', () {
      late List<int> starts;
      final stop = ViaAhead.candidates(_p(1000, 0), _p(4000, 1500), 90);
      late String firstStop;
      setUp(() {
        starts = [];
        firstStop = '${stop.first.latitude}';
      });

      Rerouter slow(Duration Function(Uri) latency) => Rerouter(
        _Router((u) => answer(u), asked, latency: latency, starts: starts),
        () => DateTime(2026),
        stagger: const Duration(milliseconds: 150),
      );

      test('the second stop starts a stagger after the first, not after its answer', () async {
        answer = (u) => [turnRound];
        final watch = Stopwatch()..start();
        await run(
          slow((u) => u.queryParameters.containsKey('via') ? const Duration(milliseconds: 400) : Duration.zero),
        );
        expect(starts, hasLength(2));
        expect(starts[1] - starts[0], inInclusiveRange(140, 300), reason: 'one second apart in real life');
        expect(watch.elapsedMilliseconds, lessThan(150 + 400 + 200), reason: 'both ran side by side');
      });

      test('a fine first stop: the second is never asked', () async {
        answer = (u) => u.queryParameters.containsKey('via') ? [good] : [turnRound];
        final routes = await run(slow((_) => Duration.zero));
        expect(routes!.first, good);
        expect(starts, hasLength(1));
      });

      test('the first fine answer is taken, a later one changes nothing', () async {
        final second = stop.last;
        final late = _route([_p(1000, 0), second, _p(4000, 1500)]);
        answer = (u) => u.queryParameters['at'] == firstStop ? [good] : [late];
        // the first stop answers slowly, the second quickly: the second is there first
        final routes = await run(
          slow((u) => u.queryParameters['at'] == firstStop ? const Duration(milliseconds: 500) : Duration.zero),
        );
        expect(routes!.first, late);
        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(routes.first, late);
      });

      test('a failing first stop does not stop the second', () async {
        final second = stop.last;
        final viaRoute = _route([_p(1000, 0), second, _p(4000, 1500)]);
        answer = (u) {
          if (u.queryParameters['at'] == firstStop) throw RoutingException('no route');
          return u.queryParameters.containsKey('via') ? [viaRoute] : [turnRound];
        };
        final routes = await run(slow((_) => Duration.zero));
        expect(routes!.first, viaRoute);
      });
    });

    test('not again while the same time off the route lasts, again after it', () async {
      answer = (_) => [turnRound];
      var now = DateTime(2026);
      final r = Rerouter(_Router((u) => answer(u), asked), () => now, stagger: const Duration(milliseconds: 20));
      await run(r);
      expect(asked, hasLength(3));
      asked.clear();
      now = now.add(const Duration(minutes: 5));
      await run(r); // still off the route: only the plain question
      expect(asked, hasLength(1));
      asked.clear();
      r.reset(); // back on a route: the next time off the route may ask again
      now = now.add(const Duration(minutes: 5));
      await run(r);
      expect(asked, hasLength(3));
    });

    test('a dead end: the first route is taken after the stops, no more', () async {
      answer = (_) => [turnRound];
      final routes = await run(rerouter());
      expect(routes!.first, turnRound);
      expect(asked, hasLength(3));
    });

    test('a route clear of what the driver reported comes before one the rules like better', () async {
      answer = (_) => [good, turnRound];
      final res = await rerouter().attempt(
        from: _p(1000, 0),
        to: _p(4000, 1500),
        mode: TravelMode.car,
        heading: 90,
        onStart: () {},
        announce: () {},
        rules: _rules(),
        avoid: [_p(2500, 1500)],
      );
      expect(res.routes!.first, turnRound);
    });

    test('every question, also with a stop, names what the driver reported', () async {
      final router = _Router((_) => [turnRound], asked);
      final block = [_p(2500, 0)];
      await Rerouter(router, () => DateTime(2026), stagger: const Duration(milliseconds: 20)).attempt(
        from: _p(1000, 0),
        to: _p(4000, 1500),
        mode: TravelMode.car,
        heading: 90,
        onStart: () {},
        announce: () {},
        rules: _rules(),
        avoid: block,
      );
      expect(router.avoided, [block, block, block]);
    });

    test('without a known direction there is no second try', () async {
      answer = (_) => [turnRound];
      await run(rerouter(), heading: null);
      expect(asked, hasLength(1));
    });
  });

  group('the engine', () {
    test('a turn round is not announced in the first 2 km of a new route', () {
      final said = <String>[];
      final r = _route([_p(0, 0), _p(3000, 0)], steps: [(300, 'B', 'uturn')]);
      final engine = NavigationEngine(_route([_p(0, 0), _p(100, 0)]), onAnnounce: said.add)..replaceRoute(r);
      for (var m = 0.0; m <= 320; m += 20) {
        engine.update(_p(m, 0), speed: 10, heading: 0);
      }
      expect(said, isEmpty);
    });

    test('at the start of a navigation it is announced as usual', () {
      final said = <String>[];
      final r = _route([_p(0, 0), _p(3000, 0)], steps: [(300, 'B', 'uturn')]);
      final engine = NavigationEngine(r, onAnnounce: said.add);
      for (var m = 0.0; m <= 320; m += 20) {
        engine.update(_p(m, 0), speed: 10, heading: 0);
      }
      expect(said, isNotEmpty);
    });

    test('leaving the road with the heading away is believed after two fixes', () {
      final engine = NavigationEngine(_route([_p(0, 0), _p(4000, 0)]));
      var fixes = 0;
      var off = false;
      while (!off && fixes < 10) {
        fixes++;
        off = engine.update(_p(1000, 12.0 * fixes), accuracy: 5, speed: 10, heading: 90).offRoute;
      }
      // 12 m per fix: beyond 25 m from the road at the third fix, believed at the fourth
      final plain = NavigationEngine(_route([_p(0, 0), _p(4000, 0)]));
      var plainFixes = 0;
      off = false;
      while (!off && plainFixes < 10) {
        plainFixes++;
        off = plain.update(_p(1000, 12.0 * plainFixes), accuracy: 5, speed: 10).offRoute;
      }
      expect(fixes, lessThan(plainFixes));
    });

    test('no false alarm: a noisy fix beside the road while the heading follows it', () {
      final engine = NavigationEngine(_route([_p(0, 0), _p(4000, 0)]));
      for (var i = 0; i < 10; i++) {
        final st = engine.update(_p(500 + 20.0 * i, 35), accuracy: 5, speed: 10, heading: 0);
        expect(st.offRoute, isFalse);
      }
    });

    test('one odd fix with the heading across the road is not believed', () {
      final engine = NavigationEngine(_route([_p(0, 0), _p(4000, 0)]));
      engine.update(_p(1000, 0), accuracy: 5, speed: 10, heading: 0);
      expect(engine.update(_p(1010, 30), accuracy: 5, speed: 10, heading: 90).offRoute, isFalse);
      expect(engine.update(_p(1020, 0), accuracy: 5, speed: 10, heading: 0).offRoute, isFalse);
      expect(engine.needsReroute, isFalse);
    });
  });
}

/// A router that answers from a function, to see what is asked.
class _Router extends RoutingService {
  final List<RouteResult> Function(Uri) _answer;
  final List<Uri> _asked;
  final Duration Function(Uri) latency;
  final List<int>? starts;
  final _clock = Stopwatch()..start();

  /// The places to avoid of every question, in order.
  final avoided = <List<LatLng>>[];
  _Router(this._answer, this._asked, {this.latency = _none, this.starts});
  static Duration _none(Uri _) => Duration.zero;

  @override
  Future<List<RouteResult>> routeWithin(
    LatLng from,
    LatLng to, {
    TravelMode mode = TravelMode.car,
    bool alternatives = true,
    double? startBearing,
    int bearingRange = 60,
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
  }) async {
    final url = Uri.parse('https://x/route').replace(
      queryParameters: {
        'alternatives': '$alternatives',
        if (startBearing != null) 'bearings': '${startBearing.round()},$bearingRange',
      },
    );
    _asked.add(url);
    return _answer(url);
  }

  @override
  Future<List<RouteResult>> route(
    LatLng from,
    LatLng to, {
    TravelMode mode = TravelMode.car,
    bool alternatives = true,
    double? startBearing,
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
  }) async {
    final url = Uri.parse('https://x/route').replace(
      queryParameters: {
        'alternatives': '$alternatives',
        if (startBearing != null) 'bearings': '${startBearing.round()},60',
        if (via.isNotEmpty) 'via': '${via.length}',
        if (via.isNotEmpty) 'at': '${via.first.latitude}',
      },
    );
    avoided.add(avoid);
    _asked.add(url);
    if (via.isNotEmpty) starts?.add(_clock.elapsedMilliseconds);
    await Future<void>.delayed(latency(url));
    return _answer(url);
  }
}
