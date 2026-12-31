import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/accident_avoider.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/detour.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/road_reporter.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/traffic_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres, {double east = 0}) => LatLng(50 + metres * _m, 10 + east * _m * 1.556);

RouteResult _route(List<LatLng> points) {
  final c = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: c.last,
    duration: 300,
    mode: TravelMode.car,
    cumulative: c,
  );
}

RouteResult _straight() => _route([_at(0), _at(6000)]);
RouteResult _around() => _route([_at(0), _at(100), _at(300, east: 2000), _at(4500, east: 2000), _at(5000), _at(6000)]);

/// Every question waits until the test answers it.
class _Router extends RoutingService {
  final asked = <({LatLng to, Completer<List<RouteResult>> answer})>[];

  @override
  Future<List<RouteResult>> route(
    LatLng from,
    LatLng to, {
    TravelMode mode = TravelMode.car,
    bool alternatives = true,
    double? startBearing,
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
  }) {
    final answer = Completer<List<RouteResult>>();
    asked.add((to: to, answer: answer));
    return answer.future;
  }
}

class _Host implements ReporterHost {
  @override
  int? get ownLimit => null;
  @override
  NavigationEngine? engine = NavigationEngine(_straight(), onAnnounce: (_) {});
  @override
  LatLng? destination = _at(6000);
  @override
  LatLng? get me => _at(0);
  @override
  double? get heading => 0;
  @override
  double get along => 0;
  @override
  bool get disposed => false;
  RouteResult get route => engine!.route;
  @override
  void adopt(RouteResult r) => engine!.replaceRoute(r);

  /// The driver picks a car park: the engine stays, the rest is new.
  RouteResult toCarPark() {
    destination = _at(5000, east: 500);
    final r = _route([_at(0), _at(4000), _at(5000, east: 500)]);
    adopt(r);
    return r;
  }
}

RouteTrafficEvent _accident() => RouteTrafficEvent(
  event: TrafficEvent(
    id: 'acc',
    road: 'A8',
    kind: TrafficKind.jam,
    title: 'A8',
    subtitle: '',
    description: '',
    position: _at(2000),
    geometry: [_at(2000), _at(3000)],
    blocked: false,
    future: false,
    accident: true,
  ),
  alongStart: 2000,
  alongEnd: 3000,
  offset: 0,
  blocksRoute: false,
);

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _Router router;
  late _Host host;
  late RoadReporter reporter;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    router = _Router();
    host = _Host();
    reporter = RoadReporter(
      routing: router,
      storage: StorageService(),
      now: () => DateTime(2026),
      onChange: () {},
      navigation: host,
    );
  });

  test('a closure is asked for again when the route changed before the answer', () async {
    final done = reporter.reportBlock(ReportKind.closure);
    await _settle();
    // The recalculation that was already running comes first and leads through.
    host.adopt(_straight());
    router.asked[0].answer.complete([_around()]);
    await _settle();
    expect(router.asked.length, 2);
    router.asked[1].answer.complete([_straight(), _around()]);
    expect(await done, BlockOutcome.rerouted);
    final closure = reporter.reports.all.single; // no second mark
    expect(passesNear(host.route, closure.position), isFalse);
  });

  test('the second question goes to the new destination', () async {
    final done = reporter.reportBlock(ReportKind.closure);
    await _settle();
    final parking = host.toCarPark();
    router.asked[0].answer.complete([_around()]);
    await _settle();
    expect(host.route, same(parking));
    expect(router.asked[1].to, host.destination);
    router.asked[1].answer.complete([_around()]);
    expect(await done, BlockOutcome.rerouted);
  });

  test('a new route that keeps clear of the closure by itself stays', () async {
    final done = reporter.reportBlock(ReportKind.closure);
    await _settle();
    final clear = _around();
    host.adopt(clear);
    router.asked[0].answer.complete([_around()]);
    expect(await done, BlockOutcome.rerouted);
    expect(host.route, same(clear));
    expect(router.asked.length, 1);
  });

  test('it is asked twice at most, then the driver is told', () async {
    final done = reporter.reportBlock(ReportKind.closure);
    await _settle();
    host.adopt(_straight());
    router.asked[0].answer.complete([_around()]);
    await _settle();
    host.adopt(_straight());
    router.asked[1].answer.complete([_around()]);
    expect(await done, BlockOutcome.noDetour);
    expect(router.asked.length, 2);
    expect(reporter.notice!.outcome, BlockOutcome.noDetour);
  });

  test('"Rückgängig" leads to the destination chosen meanwhile', () async {
    final r = reporter.reports.add(ReportKind.closure, _at(250));
    final done = reporter.undo(r.id);
    await _settle();
    final parking = host.toCarPark();
    router.asked[0].answer.complete([_straight()]);
    await _settle();
    expect(host.route, same(parking));
    expect(router.asked[1].to, host.destination);
    router.asked[1].answer.complete([parking]);
    await done;
  });

  test('a way round an accident does not lead back to the old destination', () async {
    final avoider = AccidentAvoider(router, host, (_) {}, (_) {});
    final done = avoider.check([_accident()]);
    await _settle();
    final parking = host.toCarPark();
    expect(await avoider.check([_accident()]), isFalse); // still asking
    router.asked[0].answer.complete([_around()]);
    await done;
    expect(host.route, same(parking));
  });

  test('taking a way round an accident back does not lead to the old destination', () async {
    BlockNotice? notice;
    final avoider = AccidentAvoider(router, host, (_) {}, (n) => notice = n);
    final done = avoider.check([_accident()]);
    await _settle();
    router.asked[0].answer.complete([_around()]);
    await done;
    final undo = notice!.undo!;
    final parking = host.toCarPark();
    await undo();
    expect(host.route, same(parking));
  });
}
