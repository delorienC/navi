import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/accident_avoider.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/road_reporter.dart';
import 'package:navi/models.dart';
import 'package:navi/services/exit_service.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/texts_accident.dart';
import 'package:navi/traffic_models.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres, {double east = 0}) => LatLng(50 + metres * _m, 10 + east * _m * 1.556);

RouteResult _route(List<LatLng> points) {
  final cumulative = cumulativeDistances(points);
  return RouteResult(
      points: points,
      steps: [
        RouteStep(
            maneuver: Maneuver(type: 'depart', location: points.first),
            name: '',
            ref: 'A 8',
            distance: cumulative.last,
            duration: 100)
      ],
      distance: cumulative.last,
      duration: 3000,
      mode: TravelMode.car,
      cumulative: cumulative);
}

final _straight = _route([_at(0), _at(40000)]);

/// Leaves at [exit] metres, drives 2 km east of the road and comes back at
/// [back] metres.
RouteResult _round(double exit, double back) => _route([
      _at(0),
      _at(exit),
      _at(exit + 300, east: 2000),
      _at(back - 300, east: 2000),
      _at(back),
      _at(40000),
    ]);

Junction _exitAt(double m) => Junction(at: _at(m), exitRamp: [_at(m), _at(m + 300, east: 150)]);
final _entry = Junction(at: _at(22000), entryRamp: [_at(21700, east: 150), _at(22000)]);

class _Exits extends ExitService {
  final List<Junction> all;
  bool offline = false;
  int asked = 0;
  _Exits(this.all) : super(OverpassService());

  @override
  Future<List<Junction>> junctionsAlong(List<LatLng> line) async {
    asked++;
    if (offline) throw OverpassException('offline');
    return all;
  }
}

/// Answers by what is asked: [alternatives] gives the server's own routes, a
/// via point gives what [byVia] makes of the ramp (null: the straight road).
class _Router extends RoutingService {
  final List<RouteResult> alternatives;
  final RouteResult? Function(List<LatLng> via) byVia;
  bool offline = false;
  int asked = 0;
  _Router(this.alternatives, this.byVia);

  @override
  Future<List<RouteResult>> route(LatLng from, LatLng to,
      {TravelMode mode = TravelMode.car,
      bool alternatives = true,
      double? startBearing,
      List<LatLng> via = const [],
      List<LatLng> avoid = const []}) async {
    asked++;
    if (offline) throw RoutingException('offline', unreachable: true);
    if (via.isEmpty) return this.alternatives;
    return [byVia(via) ?? _straight];
  }
}

class _Host implements ReporterHost {
  RouteResult? adopted;
  final NavigationEngine _engine = NavigationEngine(_straight, onAnnounce: (_) {});
  @override
  NavigationEngine? get engine => _engine;
  @override
  LatLng? get me => _at(100);
  @override
  LatLng? get destination => _at(40000);
  @override
  double? get heading => 0;
  @override
  double get along => 100;
  @override
  bool get disposed => false;
  @override
  void adopt(RouteResult route) => adopted = route;
}

final _jam = [
  RouteTrafficEvent(
      event: TrafficEvent(
          id: 'acc',
          road: 'A8',
          kind: TrafficKind.jam,
          title: 'A8',
          subtitle: '',
          description: '',
          position: _at(20000),
          geometry: [_at(20000), _at(21000)],
          blocked: false,
          future: false,
          accident: true),
      alongStart: 20000,
      alongEnd: 21000,
      offset: 0,
      blocksRoute: false)
];

/// Which exit a via list starts at, by the ramp point's distance along the road.
double _exitOf(List<LatLng> via) =>
    projectOnLine(via.first, _straight.points, _straight.cumulative).along;

void main() {
  late List<String> said;
  late List<BlockNotice?> notices;
  late _Host host;
  late _Exits exits;

  AccidentAvoider build(_Router router) =>
      AccidentAvoider(router, host, said.add, notices.add, exits: exits);

  setUp(() {
    said = [];
    notices = [];
    host = _Host();
    exits = _Exits([_exitAt(5000), _exitAt(14000), _exitAt(19000), _entry]);
  });

  test('the server finds no way: the last exit before the jam is taken, not the first', () async {
    final taken = <double>[];
    final router = _Router([_straight], (via) {
      taken.add(_exitOf(via));
      return _round(_exitOf(via), 22000);
    });
    await build(router).check(_jam);
    expect(taken.single, closeTo(19000, 150));
    expect(host.adopted, isNotNull);
    expect(said, [AccidentTexts.speakSearching, AccidentTexts.speakFound]);
    expect(notices.single!.undo, isNotNull);
  });

  test('a new route that drives back into the jam gets a joining point behind it', () async {
    final seen = <int>[];
    final router = _Router([_straight], (via) {
      seen.add(via.length);
      return via.length == 1 ? _straight : _round(_exitOf(via), 22000);
    });
    await build(router).check(_jam);
    expect(seen, [1, 2]);
    expect(host.adopted, isNotNull);
  });

  test('if the last exit gives no clean route, the one before it is tried', () async {
    final tried = <double>[];
    final router = _Router([_straight], (via) {
      final at = _exitOf(via);
      tried.add(at);
      return at > 18000 ? _straight : _round(at, 22000);
    });
    await build(router).check(_jam);
    expect(tried.toSet().map((e) => (e / 1000).round()), {19, 14});
    expect(host.adopted, isNotNull);
  });

  test('when no exit helps, the old route stays and it is said', () async {
    final router = _Router([_straight], (_) => _straight);
    await build(router).check(_jam);
    expect(host.adopted, isNull);
    expect(said.last, AccidentTexts.speakNone);
    expect(router.asked, lessThanOrEqualTo(6));
  });

  test('no exit before the jam: the old route stays', () async {
    exits = _Exits([_entry]);
    await build(_Router([_straight], (_) => _straight)).check(_jam);
    expect(host.adopted, isNull);
    expect(said.last, AccidentTexts.speakNone);
  });

  test('a network failure is not a try: it is repeated, three times at most, "offline" said once',
      () async {
    final router = _Router([_straight], (via) => _round(_exitOf(via), 22000))..offline = true;
    final avoider = build(router);
    for (var i = 0; i < 5; i++) {
      await avoider.check(_jam);
    }
    expect(router.asked, 3);
    expect(said.where((s) => s == AccidentTexts.speakOffline), hasLength(1));
    expect(said.where((s) => s == AccidentTexts.speakSearching), hasLength(1));
    expect(host.adopted, isNull);
  });

  test('after a failure the next report tries again and can succeed', () async {
    final router = _Router([_straight], (via) => _round(_exitOf(via), 22000))..offline = true;
    final avoider = build(router);
    await avoider.check(_jam);
    router.offline = false;
    expect(await avoider.check(_jam), isTrue);
    expect(host.adopted, isNotNull);
  });

  test('the exit data failing counts as a failure, not as "no way"', () async {
    exits.offline = true;
    final router = _Router([_straight], (_) => _straight);
    final avoider = build(router);
    await avoider.check(_jam);
    expect(said.last, AccidentTexts.speakOffline);
    exits.offline = false;
    expect(await avoider.check(_jam), isTrue);
    expect(said.last, AccidentTexts.speakNone);
  });
}
