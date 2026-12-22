import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/reroute_rules.dart';
import 'package:navi/logic/rerouter.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';

import 'support/fakes.dart';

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
          duration: 0),
      for (final s in steps)
        RouteStep(
            maneuver: Maneuver(type: 'turn', modifier: s.$3, location: pointAlong(pts, cum, s.$1)),
            name: s.$2,
            distance: 0,
            duration: 0,
            alongRoute: s.$1),
      RouteStep(
          maneuver: Maneuver(type: 'arrive', location: pts.last),
          name: '',
          distance: 0,
          duration: 0,
          alongRoute: cum.last),
    ],
    distance: cum.last,
    duration: cum.last / 14,
    mode: TravelMode.car,
    cumulative: cum,
  );
}

/// The old route: 4 km north. It was left at 1000 m.
final _old = _route([_p(0, 0), _p(4000, 0)]);
RerouteRules _rules({double? heading = 90}) =>
    RerouteRules(old: _old, leaveAlong: 1000, heading: heading);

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

    Rerouter rerouter() {
      final json = osrmNorth();
      final client = MockClient((r) async {
        asked.add(r.url);
        answer(r.url);
        return jsonResponse(json);
      });
      return Rerouter(_Router(client, (u) => answer(u), asked), () => DateTime(2026));
    }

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

    test('if none is fine, one more try with a narrower direction', () async {
      answer = (u) => u.queryParameters['bearings']?.endsWith(',25') ?? false ? [good] : [turnRound];
      final routes = await run(rerouter());
      expect(routes!.first, good);
      expect(asked, hasLength(2));
      expect(asked.last.queryParameters['bearings'], '90,25');
    });

    test('a dead end: the first route is taken after one more try, no third', () async {
      answer = (_) => [turnRound];
      final routes = await run(rerouter());
      expect(routes!.first, turnRound);
      expect(asked, hasLength(2));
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
      final engine = NavigationEngine(_route([_p(0, 0), _p(100, 0)]), onAnnounce: said.add)
        ..replaceRoute(r);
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
  _Router(http.Client client, this._answer, this._asked) : super(client: client);

  @override
  Future<List<RouteResult>> routeWithin(LatLng from, LatLng to,
      {TravelMode mode = TravelMode.car,
      bool alternatives = true,
      double? startBearing,
      int bearingRange = 60,
      List<LatLng> via = const []}) async {
    final url = Uri.parse('https://x/route').replace(queryParameters: {
      'alternatives': '$alternatives',
      if (startBearing != null) 'bearings': '${startBearing.round()},$bearingRange',
    });
    _asked.add(url);
    return _answer(url);
  }

  @override
  Future<List<RouteResult>> route(LatLng from, LatLng to,
      {TravelMode mode = TravelMode.car,
      bool alternatives = true,
      double? startBearing,
      List<LatLng> via = const []}) async {
    final url = Uri.parse('https://x/route').replace(queryParameters: {
      'alternatives': '$alternatives',
      if (startBearing != null) 'bearings': '${startBearing.round()},60',
    });
    _asked.add(url);
    return _answer(url);
  }
}
