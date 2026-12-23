import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/accident_avoider.dart';
import 'package:navi/logic/accident_jam.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/road_reporter.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/texts_accident.dart';
import 'package:navi/traffic_models.dart';
import 'package:navi/widgets/detour_notice.dart';
import 'package:navi/widgets/traffic_symbols.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres, {double east = 0}) =>
    LatLng(50 + metres * _m, 10 + east * _m * 1.556);

RouteResult _route(List<LatLng> points) {
  final cumulative = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: cumulative.last,
    duration: 300,
    mode: TravelMode.car,
    cumulative: cumulative,
  );
}

final _straight = _route([_at(0), _at(6000)]);

/// Leaves the road at 1000 m, passes 2 km east of the jam and comes back.
final _around = _route([
  _at(0),
  _at(1000),
  _at(1500, east: 2000),
  _at(4500, east: 2000),
  _at(5000),
  _at(6000),
]);

class _Router extends RoutingService {
  final List<RouteResult>? answer;
  int asked = 0;
  _Router(this.answer);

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
    if (answer == null) throw RoutingException('offline', unreachable: true);
    return answer!;
  }
}

class _Host implements ReporterHost {
  double alongNow;
  RouteResult? adopted;
  final NavigationEngine? _engine;
  _Host(this.alongNow, RouteResult route)
    : _engine = NavigationEngine(route, onAnnounce: (_) {});

  @override
  NavigationEngine? get engine => _engine;
  @override
  LatLng? get me => _at(alongNow);
  @override
  LatLng? get destination => _at(6000);
  @override
  double? get heading => 0;
  @override
  double get along => alongNow;
  @override
  bool get disposed => false;
  @override
  void adopt(RouteResult route) => adopted = route;
}

RouteTrafficEvent _event(
  String id,
  TrafficKind kind,
  double from,
  double to, {
  bool accident = false,
}) => RouteTrafficEvent(
  event: TrafficEvent(
    id: id,
    road: 'A8',
    kind: kind,
    title: 'A8',
    subtitle: '',
    description: '',
    position: _at(from),
    geometry: [_at(from), _at(to)],
    blocked: false,
    future: false,
    accident: accident,
  ),
  alongStart: from,
  alongEnd: to,
  offset: 0,
  blocksRoute: false,
);

final _jamWithAccident = [
  _event('acc', TrafficKind.jam, 2000, 3000, accident: true),
];

void main() {
  notice();
  late List<String> said;
  late List<BlockNotice?> notices;
  AccidentAvoider build(_Router router, _Host host) =>
      AccidentAvoider(router, host, said.add, notices.add);

  setUp(() {
    said = [];
    notices = [];
  });

  test(
    'a better route that keeps clear of the whole jam is taken and said',
    () async {
      final router = _Router([_straight, _around]);
      final host = _Host(100, _straight);
      expect(await build(router, host).check(_jamWithAccident), isTrue);
      expect(host.adopted, same(_around));
      expect(said, [AccidentTexts.speakSearching, AccidentTexts.speakFound]);
      final n = notices.single!;
      expect(n.outcome, BlockOutcome.rerouted);
      expect(n.accidentText, AccidentTexts.noticeFound);
      expect(n.undo, isNotNull);
    },
  );

  test(
    'without a route that avoids the jam the old route stays, and it is said',
    () async {
      final host = _Host(100, _straight);
      await build(_Router([_straight]), host).check(_jamWithAccident);
      expect(host.adopted, isNull);
      expect(said.last, AccidentTexts.speakNone);
      expect(notices.single!.accidentText, AccidentTexts.noticeNone);
      expect(notices.single!.undo, isNull);
    },
  );

  test('offline: the old route stays', () async {
    final host = _Host(100, _straight);
    await build(_Router(null), host).check(_jamWithAccident);
    expect(host.adopted, isNull);
    expect(said.last, AccidentTexts.speakOffline);
    expect(notices.single!.accidentText, AccidentTexts.noticeOffline);
  });

  test(
    'already inside the jam: the server is not asked, the old route stays',
    () async {
      final router = _Router([_straight, _around]);
      final host = _Host(2500, _straight);
      await build(router, host).check(_jamWithAccident);
      expect(router.asked, 0);
      expect(host.adopted, isNull);
      expect(said, [AccidentTexts.speakNone]);
    },
  );

  test('each accident gets one try only', () async {
    final router = _Router([_straight]);
    final avoider = build(router, _Host(100, _straight));
    await avoider.check(_jamWithAccident);
    expect(await avoider.check(_jamWithAccident), isFalse);
    expect(router.asked, 1);
  });

  test(
    '"Rückgängig" brings the old route back and does not try again',
    () async {
      final router = _Router([_straight, _around]);
      final host = _Host(100, _straight);
      final avoider = build(router, host);
      await avoider.check(_jamWithAccident);
      await notices.single!.undo!();
      expect(host.adopted, same(_straight));
      expect(notices.last!.accidentText, AccidentTexts.noticeUndone);
      expect(await avoider.check(_jamWithAccident), isFalse);
      expect(router.asked, 1);
    },
  );

  test(
    'an accident without a jam, or a jam without an accident, is left alone',
    () async {
      final router = _Router([_straight, _around]);
      final avoider = build(router, _Host(100, _straight));
      expect(
        await avoider.check([
          _event('a', TrafficKind.accident, 2000, 2100, accident: true),
        ]),
        isFalse,
      );
      expect(
        await avoider.check([_event('j', TrafficKind.jam, 2000, 3000)]),
        isFalse,
      );
      expect(router.asked, 0);
    },
  );

  test('a jam behind the car or far away is not taken', () async {
    final router = _Router([_straight, _around]);
    expect(
      await build(router, _Host(3500, _straight)).check(_jamWithAccident),
      isFalse,
    );
    final far = [_event('f', TrafficKind.jam, 50000, 51000, accident: true)];
    expect(await build(router, _Host(100, _straight)).check(far), isFalse);
  });

  test('the points to keep clear of cover the jam and the accident', () {
    final avoider = build(_Router([_straight]), _Host(100, _straight));
    final a = accidentJams(_jamWithAccident).single;
    final points = avoider.avoidPoints(a, _straight);
    expect(points.length, greaterThanOrEqualTo(4));
    expect(
      projectOnLine(points.first, _straight.points, _straight.cumulative).along,
      closeTo(2000, 5),
    );
    expect(
      projectOnLine(
        points[points.length - 2],
        _straight.points,
        _straight.cumulative,
      ).along,
      closeTo(3000, 5),
    );
  });

  test('no spoken line is taken as a voice command', () {
    for (final t in [
      AccidentTexts.speakSearching,
      AccidentTexts.speakFound,
      AccidentTexts.speakNone,
      AccidentTexts.speakOffline,
      AccidentTexts.speakUndone,
    ]) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
  });
}

void notice() {
  test('the strip shows the accident text and says it to a screen reader', () {
    const n = BlockNotice(
      BlockOutcome.rerouted,
      ReportKind.jam,
      accidentText: AccidentTexts.noticeFound,
    );
    expect(detourNoticeText(n), AccidentTexts.noticeFound);
    expect(detourNoticeLabel(n), AccidentTexts.noticeFound);
    expect(n.accident, isTrue);
  });

  testWidgets('the accident sign is drawn at the size asked for', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Center(
          child: TrafficSymbol(kind: TrafficKind.accident, size: 32),
        ),
      ),
    );
    expect(t.getSize(find.byType(TrafficSymbol)).height, 32);
    expect(find.text('!'), findsOneWidget);
  });
}
