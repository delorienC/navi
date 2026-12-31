import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/jam_watch.dart';
import 'package:navi/logic/road_reporter.dart';
import 'package:navi/logic/traffic_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_jam.dart';
import 'package:navi/traffic_models.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres, {double east = 0}) => LatLng(50 + metres * _m, 10 + east * _m * 1.556);

RouteResult _route(List<LatLng> points, double duration) {
  final cumulative = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: cumulative.last,
    duration: duration,
    mode: TravelMode.car,
    cumulative: cumulative,
  );
}

final _straight = _route([_at(0), _at(60000)], 2160); // 100 km/h
/// Leaves the road at 30 km and comes back at 50 km, 5 minutes longer.
final _around = _route([
  _at(0),
  _at(30000),
  _at(31000, east: 3000),
  _at(49000, east: 3000),
  _at(50000),
  _at(60000),
], 2460);

RouteTrafficEvent _jam(
  String id, {
  double from = 40000,
  double to = 44000,
  int? delay = 15,
  TrafficKind kind = TrafficKind.jam,
}) => RouteTrafficEvent(
  event: TrafficEvent(
    id: id,
    road: 'A3',
    kind: kind,
    title: '',
    subtitle: 'Köln -> Frankfurt',
    description: '',
    position: _at(from),
    geometry: [_at(from), _at(to)],
    blocked: false,
    future: false,
    delayMinutes: delay,
  ),
  alongStart: from,
  alongEnd: to,
  offset: 0,
  blocksRoute: false,
);

class _Service extends TrafficService {
  List<RouteTrafficEvent> events;
  DateTime at;
  _Service(this.events, this.at);
  @override
  Future<TrafficReport> reportFor(RouteResult route) async =>
      TrafficReport(roads: const ['A3'], events: route == _straight ? events : const [], warningsAt: {'A3': at});
}

class _Router extends RoutingService {
  List<RouteResult>? answer = [_straight, _around];
  int asked = 0;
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
    asked++;
    return answer ?? (throw RoutingException('offline', unreachable: true));
  }
}

class _Host implements ReporterHost {
  @override
  int? get ownLimit => null;
  double alongNow = 0;
  RouteResult? adopted;
  NavigationEngine? current = NavigationEngine(_straight, onAnnounce: (_) {});
  @override
  NavigationEngine? get engine => current;
  @override
  LatLng? get me => _at(alongNow);
  @override
  LatLng? destination = _at(60000);
  @override
  double? get heading => 0;
  @override
  double get along => alongNow;
  @override
  bool get disposed => false;
  @override
  void adopt(RouteResult route) {
    adopted = route;
    current!.replaceRoute(route);
  }
}

void main() {
  late DateTime now;
  late _Service service;
  late _Router router;
  late _Host host;
  late TrafficWatch traffic;
  late JamWatch jams;
  late List<String> said;
  late List<JamNotice> notices;

  setUp(() {
    now = DateTime(2026, 12, 24, 17);
    service = _Service([_jam('a')], now);
    router = _Router();
    host = _Host();
    said = [];
    notices = [];
    jams = JamWatch(router, null, host, () => now, said.add, (n) => notices.add(n as JamNotice));
    traffic = TrafficWatch(service, () => jams.check(traffic), now: () => now);
  });

  /// The next data, [minutes] later.
  Future<void> next(List<RouteTrafficEvent> events, {int minutes = 3}) async {
    now = now.add(Duration(minutes: minutes));
    service
      ..events = events
      ..at = now;
    await traffic.load(host.engine!.route);
    await pumpEventQueue();
  }

  Future<void> start() async {
    await traffic.load(_straight);
    await pumpEventQueue();
  }

  void drive(double from, double to, double kmh) {
    for (var a = from; a <= to; a += 100) {
      host.alongNow = a;
      now = now.add(Duration(milliseconds: (100 / kmh * 3.6 * 1000).round()));
      jams.moved();
    }
  }

  test('at the start the jam is told with its length, and a detour is looked for, not taken', () async {
    await start();
    expect(said, [JamTexts.speak('A3', 40000, 4000, 15)]);
    expect(notices.single.news, JamNews.ahead);
    expect(router.asked, 1);
    drive(0, 26000, 100);
    expect(host.adopted, isNull);
  });

  test('the same jam under a new id is not told again', () async {
    await start();
    await next([_jam('b', from: 39000)]);
    expect(said, hasLength(1));
    expect(router.asked, 1);
  });

  test('gone in newer data: it is said, and the route stays', () async {
    await start();
    await next([]);
    expect(said.last, JamTexts.goneSpoken);
    expect(notices.last.news, JamNews.gone);
    drive(0, 39000, 100);
    expect(host.adopted, isNull);
  });

  test('without newer data a missing jam is not called gone', () async {
    await start();
    service.events = [];
    await traffic.load(_straight);
    expect(said, hasLength(1));
  });

  test('shortly before the turn the detour is taken if the jam is still there; it can be undone', () async {
    await start();
    drive(0, 20000, 100);
    await next([_jam('b')]);
    drive(20000, 26900, 100);
    expect(host.adopted, isNull);
    drive(26900, 27300, 100);
    expect(host.adopted, same(_around));
    expect(said.last, JamTexts.detourSpoken(10));
    await notices.last.undo!();
    expect(host.adopted, same(_straight));
    await next([_jam('c')]);
    drive(27300, 29500, 100);
    expect(host.adopted, same(_straight));
  });
  test('shortly before the turn a detour is not undone towards an old destination', () async {
    await start();
    drive(0, 20000, 100);
    await next([_jam('b')]);
    drive(20000, 26900, 100);
    expect(host.adopted, isNull);
    drive(26900, 27300, 100);
    expect(host.adopted, same(_around));
    expect(said.last, JamTexts.detourSpoken(10));
    host.destination = _at(1000);
    host.adopt(_around);
    await notices.last.undo!();
    expect(host.engine!.route, same(_around));
  });

  test('a detour that saves too little is not taken, and that is said', () async {
    service.events = [_jam('a', delay: 6)];
    await start();
    drive(0, 20000, 100);
    await next([_jam('a', delay: 6)]);
    drive(20000, 27300, 100);
    expect(host.adopted, isNull);
    expect(said.last, JamTexts.staysSpoken);
  });

  test('offline at first: the detour is looked for again with the next data', () async {
    router.answer = null;
    await start();
    router.answer = [_straight, _around];
    await next([_jam('a')]);
    drive(0, 27300, 100);
    expect(host.adopted, isNull, reason: 'data are 16 minutes old by now');
    await next([_jam('a')], minutes: 0);
    drive(27300, 27500, 100);
    expect(host.adopted, same(_around));
  });

  test('driving freely through half of it takes the jam away, also from the map', () async {
    router.answer = [_straight];
    await start();
    drive(40000, 41900, 100);
    expect(traffic.ahead(41900), hasLength(1));
    drive(42000, 42200, 100);
    expect(said.last, JamTexts.freeSpoken);
    expect(traffic.ahead(42200, withDismissed: true), isEmpty);
    await next([_jam('b')]);
    expect(traffic.ahead(42200, withDismissed: true), isEmpty);
  });

  test('crawling through it leaves the jam', () async {
    router.answer = [_straight];
    await start();
    drive(40000, 43000, 25);
    expect(said, isNot(contains(JamTexts.freeSpoken)));
  });

  test('spoken texts end on no command and no number', () {
    for (final t in [
      JamTexts.speak('A3', 40000, 1000, 1),
      JamTexts.speak('A3', 40000, 4000, null),
      JamTexts.goneSpoken,
      JamTexts.freeSpoken,
      JamTexts.detourSpoken(5),
      JamTexts.staysSpoken,
    ]) {
      expect(t, isNot(matches(RegExp(r'(Stau|Sperre|Baustelle|\d)\.?$'))));
    }
    expect(
      JamTexts.speak('A3', 40000, 1000, 1),
      contains('ein Stau von einem Kilometer Länge, das kostet etwa eine Minute extra.'),
    );
  });
}
