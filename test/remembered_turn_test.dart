import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/remembered_limits.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m, {double east = 0}) => LatLng(50 + m * _metre, 10.0 + east * _metre * 1.5557);

final _day = DateTime(2026, 12, 21, 9);

OwnTrail _trail(int kmh, List<LatLng> way, {Duration after = Duration.zero, LatLng? to, bool? turned}) => OwnTrail(
  sign: kmh,
  kmh: kmh,
  roadClass: RoadClass.rural,
  from: way.first,
  to: to ?? way.last,
  turned: turned,
  startedAt: _day.add(after),
  endedAt: _day.add(after + const Duration(seconds: 5)),
  path: way,
);

List<LatLng> _north(double a, double b) => [for (var m = a; m <= b; m += 20) _at(m)];

/// A route north to 2000 m that begins at [from], with one manoeuvre of [type]
/// and [modifier] at 1000 m.
RouteResult _routeWith(String type, [String? modifier, double from = 0]) {
  final json = osrmNorth();
  final way = ((json['routes'] as List).first as Map)['geometry'] as Map;
  way['coordinates'] = [
    for (final m in [from, (from + 2000) / 2, 2000.0]) [10.0, _at(m).latitude],
  ];
  final legs = ((json['routes'] as List).first as Map)['legs'] as List;
  (legs.first as Map)['steps'] = [
    {
      'distance': 1000.0 - from,
      'duration': 70.0,
      'name': 'Hauptstraße',
      'maneuver': {
        'type': 'depart',
        'location': [10.0, _at(from).latitude],
      },
    },
    {
      'distance': 1000.0,
      'duration': 70.0,
      'name': 'Weg',
      'maneuver': {
        'type': type,
        'modifier': ?modifier,
        'location': [10.0, _at(1000).latitude],
      },
    },
    {
      'distance': 0.0,
      'duration': 0.0,
      'name': '',
      'maneuver': {
        'type': 'arrive',
        'location': [10.0, 50.018],
      },
    },
  ];
  return RoutingService.parseOsrm(json, TravelMode.car).first;
}

/// No map data (the server fails), so only the manoeuvres of the route count.
OverpassService _noData() =>
    OverpassService(client: MockClient((_) async => jsonResponse({'remark': 'runtime error'})), wait: (_) async {});

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late DateTime now;
  late StorageService storage;
  late SpeedWatch watch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 9);
    storage = StorageService();
    watch = SpeedWatch(_noData(), storage: storage, now: () => now);
  });
  tearDown(() => watch.dispose());

  /// Where along the route which own limit held, a fix every 20 m;
  /// the route begins at [start].
  Map<int, int?> drive(double from, double to, {double start = 0}) {
    final held = <int, int?>{};
    for (var m = from; m <= to; m += 20) {
      now = now.add(const Duration(seconds: 1));
      watch.update(_at(m), 0, 20, along: m - start);
      held[m.round()] = watch.own.sign;
    }
    return held;
  }

  group('a remembered limit that began before a turn', () {
    test('goes on through the turn to its saved end', () async {
      await storage.addOwnTrail(_trail(80, _north(960, 1600)));
      watch.start(_routeWith('off ramp'));
      await _settle();
      final held = drive(900, 1700);
      for (final m in [1000, 1020, 1100, 1300, 1580]) {
        expect(held[m], 80, reason: 'at $m m');
      }
      expect(held[1640], isNull);
    });

    test('a limit the driver sets on it still ends at the turn', () async {
      await storage.addOwnTrail(_trail(80, _north(800, 1600)));
      watch.start(_routeWith('off ramp'));
      await _settle();
      expect(drive(780, 860)[860], 80);
      watch.tapSign(60);
      final held = drive(880, 1100);
      expect(held[1000], 60);
      expect(held[1040], isNull);
    });

    test('saved up to the turn only, it ends there', () async {
      await storage.addOwnTrail(_trail(80, _north(600, 1000)));
      watch.start(_routeWith('off ramp'));
      await _settle();
      final held = drive(580, 1100);
      expect(held[980], 80);
      expect(held[1040], isNull);
    });

    test('free drive: goes on round the corner of the way driven, not on another road', () async {
      final corner = [..._north(200, 500), for (var e = 20.0; e <= 400; e += 20) _at(500, east: e)];
      await storage.addOwnTrail(_trail(80, corner));
      Future<int?> goes(List<(LatLng, double)> fixes) async {
        watch.stop();
        watch.startFree();
        await _settle();
        for (final (at, heading) in fixes) {
          now = now.add(const Duration(seconds: 2));
          watch.update(at, heading, 10);
        }
        return watch.own.sign;
      }

      final up = [for (var m = 160.0; m <= 500; m += 20) (_at(m), 0.0)];
      expect(await goes([...up, for (var e = 20.0; e <= 300; e += 20) (_at(500, east: e), 90.0)]), 80);
      expect(await goes([...up, for (var e = 20.0; e <= 300; e += 20) (_at(500, east: -e), 270.0)]), isNull);
    });
  });

  group('a limit said just before an exit', () {
    /// "Tempo 60" 60 m before the exit, which the car then takes.
    Future<void> sayAndLeave() async {
      watch.start(_routeWith('off ramp'));
      await _settle();
      drive(900, 940);
      watch.tapSign(60);
      expect(drive(960, 1100)[1100], isNull);
      await _settle();
      watch.stop();
    }

    test('does not show on the main road', () async {
      await sayAndLeave();
      expect(await storage.ownTrails(), hasLength(1));
      watch.start(_routeWith('depart'));
      await _settle();
      expect(drive(900, 1200).values.toSet(), {null});
    });

    test('shows again when the route takes the exit', () async {
      await sayAndLeave();
      watch.start(_routeWith('off ramp'));
      await _settle();
      expect(drive(900, 1200)[980], 60);
    });

    test('free drive leaves it out: nobody knows the way', () async {
      await sayAndLeave();
      watch.startFree();
      await _settle();
      expect(drive(900, 1200).values.toSet(), {null});
    });

    test('said again on the main road and driven on, it counts there', () async {
      await sayAndLeave();
      watch.start(_routeWith('depart'));
      await _settle();
      drive(900, 940);
      watch.tapSign(60);
      drive(960, 1300);
      watch.stop();
      await _settle();
      watch.start(_routeWith('depart'));
      await _settle();
      expect(drive(900, 1200)[1100], 60);
    });
  });

  group('a limit said shortly before the end of the drive', () {
    /// "Tempo 60" at 940 m, the drive is over at 1000 m.
    Future<void> sayAndStop({bool free = false}) async {
      free ? watch.startFree() : watch.start(_routeWith('depart'));
      await _settle();
      drive(900, 940);
      watch.tapSign(60);
      drive(960, 1000);
      watch.stop();
      await _settle();
    }

    test('shows on the next drive, with a route and without', () async {
      await sayAndStop();
      watch.start(_routeWith('depart'));
      await _settle();
      expect(drive(900, 1200)[980], 60);
      watch.stop();
      await _settle();
      watch.startFree();
      await _settle();
      expect(drive(900, 1200)[960], 60);
    });

    test('said without a route it shows as well', () async {
      await sayAndStop(free: true);
      watch.startFree();
      await _settle();
      expect(drive(900, 1200)[960], 60);
    });
  });

  test('stretches saved before it was noted what ended them: the way driven tells', () {
    bool turn(OwnTrail t) => saidForTurn(t, [t]);
    expect(turn(_trail(60, _north(500, 560))), isFalse, reason: 'straight up to its end');
    final past = [..._north(500, 540), _at(565)];
    expect(turn(_trail(60, past, to: _at(540))), isTrue, reason: 'the way goes on past the turn');
    expect(turn(_trail(60, [_at(500), _at(530), _at(530, east: 25)])), isTrue, reason: 'round a corner');
    expect(turn(_trail(60, _north(500, 520))), isTrue, reason: 'over at once');
    expect(OwnTrail.decode(_trail(60, past).encode())!.turned, isNull);
    expect(OwnTrail.decode(_trail(60, past, turned: true).encode())!.turned, isTrue);
  });

  group('a new route while a remembered limit holds', () {
    setUp(() async {
      await storage.addOwnTrail(_trail(80, _north(600, 1600)));
      watch.start(_routeWith('off ramp'));
      await _settle();
      expect(drive(580, 800)[800], 80);
    });

    test('from the same start: it goes on through the turn to its end', () async {
      watch.start(_routeWith('off ramp'));
      await _settle();
      final held = drive(820, 1700);
      expect(held[1100], 80);
      expect(held[1580], 80);
      expect(held[1640], isNull);
    });

    test('from the car on: its end counts in the metres of the new route', () async {
      watch.start(_routeWith('off ramp', null, 800));
      await _settle();
      final held = drive(820, 1700, start: 800);
      expect(held[1100], 80);
      expect(held[1580], 80);
      expect(held[1640], isNull);
    });

    test('away from the way driven then: nothing of it is found', () {
      final other = _routeWith('off ramp', null, 1700);
      expect(restOfStretch(_trail(80, _north(600, 1600)), other.points, other.cumulative), isNull);
    });
  });

  test('a short limit that another one followed was one of the road', () {
    final short = _trail(60, _north(500, 540), turned: true);
    final next = _trail(80, _north(540, 900), after: const Duration(seconds: 5));
    expect(saidForTurn(short, [short]), isTrue);
    expect(saidForTurn(short, [short, next]), isFalse);
    expect(saidForTurn(_trail(60, _north(500, 600)), const []), isFalse, reason: 'far before the turn');
  });
}
