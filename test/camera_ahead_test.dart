import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/game/sign_run.dart';
import 'package:navi/logic/game/sign_spots.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';
import 'package:navi/services/sign_reader/sign_reader.dart' show SignLook;

import 'support/fake_camera.dart';
import 'support/fakes.dart';
import 'support/north_drive.dart';
import 'support/sign_looks.dart';

/// Signs that tell of what comes: the list on the left shows them while they matter.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<SignLook> seen;

  void drive(void Function(NaviController c, NorthDrive d, FakeAsync a, CameraWatch w) body, {OverpassService? roads}) {
    final camera = FakeCamera()..road = () => seen;
    seen = [];
    northDrive((c, d, a) {
      final w = CameraWatch(camera, now: () => a.getClock(DateTime(2026)).now())..attach(c);
      w.use(true);
      c.game.seeing = true;
      a.flushMicrotasks();
      body(c, d, a, w);
      w.dispose();
      a.flushMicrotasks();
    }, overpass: roads);
  }

  List<SignSpot> spots(NaviController c, {int max = 3}) => c.game.spotsNear(c.me!, 0, max: max);
  List<SignKind> kinds(NaviController c) => [for (final s in spots(c)) s.signs.first.kind];

  /// Drives past [look], which stands some 28 m behind [at].
  void pass(NorthDrive d, FakeAsync a, double at, SignLook look) {
    d.to(at - 40);
    seen = [look];
    d.to(at);
    seen = [];
    d.to(at + 80);
    a.flushMicrotasks();
  }

  test('a warning stays for a while behind its sign, without a number: it is only a guess', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.narrowRight));
      expect(kinds(c), [SignKind.narrowRight]);
      final spot = spots(c).single;
      expect((spot.behind, spot.left), (true, null));
      d.to(1180);
      expect(kinds(c), [SignKind.narrowRight]);
      d.to(1260);
      expect(kinds(c), isEmpty);
    });
  });

  test('signs about who goes first stay 200 m where no junction is known', () {
    for (final (seen, kind) in [
      (SeenSign.priorityRoad, SignKind.priorityRoad),
      (SeenSign.priority, SignKind.priority),
      (SeenSign.giveWay, SignKind.giveWay),
      (SeenSign.stop, SignKind.stop),
    ]) {
      drive((c, d, a, w) {
        pass(d, a, 700, shape(seen));
        expect(kinds(c), [kind]);
        d.to(900);
        expect(kinds(c), [kind]);
        d.to(960);
        expect(kinds(c), isEmpty);
      });
    }
  });

  test('they go just behind the next junction', () {
    Map<String, Object> way(int id, List<(double, double)> line) => {
      'type': 'way',
      'id': id,
      'geometry': [
        for (final (north, east) in line) {'lat': 50 + north / 111195, 'lon': 10 + east / 71475},
      ],
      'tags': {'highway': 'secondary'},
    };
    final roads = OverpassService(
      client: MockClient(
        (_) async => jsonResponse({
          'elements': [
            way(1, [(-500, 0), (820, 0), (3000, 0)]),
            way(2, [(820, 0), (820, 200)]),
          ],
        }),
      ),
    );
    drive(roads: roads, (c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.priorityRoad));
      expect(c.mic.banner, 'Kamera: Vorfahrtsstraße');
      expect(kinds(c), [SignKind.priorityRoad]);
      d.to(820);
      expect(kinds(c), [SignKind.priorityRoad]);
      d.to(860);
      expect(kinds(c), isEmpty);
    });
  });

  test('a bend sign of the exit beside the motorway does not begin when the car drives by', () {
    Map<String, Object> way(int id, String kind, List<(double, double)> line) => {
      'type': 'way',
      'id': id,
      'geometry': [
        for (final (north, east) in line) {'lat': 50 + north / 111195, 'lon': 10 + east / 71475},
      ],
      'tags': {'highway': kind, 'oneway': 'yes'},
    };
    for (final exit in [true, false]) {
      final roads = OverpassService(
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [
              way(1, 'motorway', [(-500, 0), (3000, 0)]),
              if (exit) way(2, 'motorway_link', [(300, 0), (500, 20), (700, 28), (760, 60), (780, 300)]),
            ],
          }),
        ),
      );
      drive(roads: roads, (c, d, a, w) {
        c.game.insert(SignKind.curveLeft, const LatLng(50 + 700 / 111195, 10 + 28 / 71475), 20);
        d.to(650);
        d.to(760);
        expect(kinds(c), exit ? isEmpty : [SignKind.curveLeft]);
      });
    }
  });

  test('a ban on overtaking stays until its end', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.noOvertaking));
      d.to(3000);
      expect(kinds(c), [SignKind.noOvertaking]);
      pass(d, a, 3100, shape(SeenSign.noOvertakingEnd));
      expect(kinds(c), isNot(contains(SignKind.noOvertaking)));
    });
  });

  test('a crossing ahead goes when the car is there', () {
    final runs = SignRuns();
    final crossing = RoadSign(id: 1, kind: SignKind.railCrossing, at: NorthDrive.at(0), bearing: 0);
    void to(double m) => runs.drive(const [], NorthDrive.at(m), 0, speedMs: 20);
    to(0);
    runs.start(crossing);
    to(100);
    expect(runs.awaits, {SignKind.railCrossing});
    runs.atPlaces(SignKind.railCrossing, [NorthDrive.at(150)]);
    expect(runs.warnings, hasLength(1));
    to(140);
    runs.atPlaces(SignKind.trafficLightHere, [NorthDrive.at(150)]);
    expect(runs.warnings, hasLength(1), reason: 'another kind');
    runs.atPlaces(SignKind.railCrossing, [NorthDrive.at(150)]);
    expect(runs.warnings, isEmpty);
  });

  test('a bend stays until it is driven, and no longer than 500 m', () {
    final sign = RoadSign(id: 1, kind: SignKind.curveLeft, at: NorthDrive.at(0), bearing: 0);
    SignRuns start() => SignRuns()
      ..drive(const [], NorthDrive.at(0), 0, speedMs: 20)
      ..start(sign);
    final runs = start();
    void to(double m, double heading) => runs.drive(const [], NorthDrive.at(m), heading, speedMs: 20);
    for (var m = 10.0; m <= 200; m += 10) {
      to(m, 0);
    }
    expect(runs.warnings, hasLength(1));
    for (final (i, h) in [350.0, 330.0, 310.0, 300.0].indexed) {
      to(210 + i * 10, h);
    }
    expect(runs.warnings, hasLength(1), reason: 'still in it');
    for (var m = 250.0; m <= 290; m += 10) {
      to(m, 300);
    }
    expect(runs.warnings, isEmpty);

    final straight = start();
    for (var m = 10.0; m <= 490; m += 10) {
      straight.drive(const [], NorthDrive.at(m), 0, speedMs: 20);
    }
    expect(straight.warnings, hasLength(1));
    straight.drive(const [], NorthDrive.at(510), 0, speedMs: 20);
    expect(straight.warnings, isEmpty);
  });

  test('so does one that is saved already, until the road loses its priority', () {
    drive((c, d, a, w) {
      c.game
        ..add([SignKind.priorityRoad], NorthDrive.at(700), 0)
        ..add([SignKind.priorityRoadEnd], NorthDrive.at(900), 0);
      d.to(860);
      expect(kinds(c), contains(SignKind.priorityRoad));
      d.to(930);
      expect(kinds(c), isNot(contains(SignKind.priorityRoad)));
    });
  });

  test('a sign is shown as soon as it is read, before the car is beside it', () {
    drive((c, d, a, w) {
      d.to(660);
      seen = [shape(SeenSign.giveWay)];
      d.to(700);
      expect(c.game.signs, isEmpty, reason: 'not put in yet');
      expect(kinds(c), [SignKind.giveWay]);
      seen = [];
      d.to(780);
      a.flushMicrotasks();
      expect(kinds(c), [SignKind.giveWay], reason: 'the junction is not known');
    });
  });

  test('one on the left side of the road is for others and not shown', () {
    drive((c, d, a, w) {
      d.to(660);
      seen = [shape(SeenSign.noEntry)];
      d.to(700);
      expect(kinds(c), isEmpty);
    });
  });

  test('"200 m" below a light counts down until the car is there', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.trafficLight, plate: (kind: PlateKind.distance, value: 200)));
      expect(c.mic.banner, 'Kamera: Ampel voraus in 200 m');
      final spot = spots(c).single;
      expect(spot.behind, isFalse);
      expect(spot.meters, closeTo(150, 25));
      d.to(900);
      expect(spots(c).single.meters, closeTo(30, 25));
      d.to(960);
      expect(spots(c), isEmpty);
    });
  });

  test('a light has no length: that is how far ahead it is', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.trafficLight, plate: (kind: PlateKind.length, value: 200)));
      expect(c.mic.banner, 'Kamera: Ampel voraus in 200 m');
      expect(c.game.signs.single.length, isNull);
      d.to(960);
      expect(spots(c), isEmpty);
    });
  });

  test('a light without a number is shown until the light the driver marked', () {
    drive((c, d, a, w) {
      c.game.add([SignKind.trafficLightHere], NorthDrive.at(1000), 0);
      pass(d, a, 700, shape(SeenSign.trafficLight));
      expect(spots(c).any((s) => s.signs.any((g) => g.kind == SignKind.trafficLight)), isTrue);
      d.to(1030);
      expect(spots(c).expand((s) => s.signs).map((s) => s.kind), isNot(contains(SignKind.trafficLight)));
    });
  });

  test('the light of the other direction does not end the warning', () {
    drive((c, d, a, w) {
      c.game.add([SignKind.trafficLightHere], NorthDrive.at(1000), 180);
      pass(d, a, 700, shape(SeenSign.trafficLight));
      d.to(1030);
      expect(kinds(c), [SignKind.trafficLight]);
    });
  });

  test('a light right behind the warning is not the one it warns of', () {
    drive((c, d, a, w) {
      c.game.add([SignKind.trafficLightHere], NorthDrive.at(740), 0);
      pass(d, a, 700, shape(SeenSign.trafficLight, plate: (kind: PlateKind.distance, value: 200)));
      bool warned() => spots(c).any((s) => s.signs.any((g) => g.kind == SignKind.trafficLight));
      expect(warned(), isTrue);
      d.to(880);
      expect(warned(), isTrue);
    });
  });

  test('"200 m" below other warnings: they begin there and hold for a while', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.unevenRoad, plate: (kind: PlateKind.distance, value: 200)));
      expect(spots(c).single.behind, isFalse);
      d.to(1000);
      expect((spots(c).single.behind, spots(c).single.left), (true, null));
      d.to(1380);
      expect(kinds(c), [SignKind.unevenRoad]);
      d.to(1480);
      expect(kinds(c), isEmpty);
    });
  });

  test('with its length it counts down, as before', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.unevenRoad, plate: (kind: PlateKind.length, value: 1000)));
      expect(spots(c).single.left, closeTo(950, 30));
    });
  });

  test('"Falsch" takes the warning out of the list, the end of all bans, too', () {
    drive((c, d, a, w) {
      pass(d, a, 700, shape(SeenSign.skid));
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(kinds(c), isEmpty);
      pass(d, a, 1200, shape(SeenSign.skid));
      expect(kinds(c), [SignKind.skid]);
      pass(d, a, 1400, shape(SeenSign.allEnd));
      expect(kinds(c), isEmpty);
    });
  });

  test('a saved warning is shown again behind its sign without the camera seeing it', () {
    drive((c, d, a, w) {
      c.game.add([SignKind.children], NorthDrive.at(900), 0);
      d.to(700);
      expect(spots(c).single.behind, isFalse);
      d.to(1100);
      expect(spots(c).single.behind, isTrue);
      d.to(1440);
      expect(spots(c), isEmpty);
    });
  });

  group('with little room', () {
    final me = NorthDrive.at(1000);
    RoadSign at(int id, SignKind kind, double m) => RoadSign(id: id, kind: kind, at: NorthDrive.at(m), bearing: 0);
    final signs = [
      at(1, SignKind.children, 800),
      at(2, SignKind.skid, 900),
      at(3, SignKind.giveWay, 1100),
      at(4, SignKind.wildlife, 1300),
      at(5, SignKind.curve, 950).lasting(400),
    ];
    List<int> order({List<RoadSign>? of, int max = 9}) => [
      for (final s in signSpotsNear(of ?? signs, me, 0, max: max, left: {5: 350}, warnings: {1: null, 2: null}))
        s.signs.first.id,
    ];

    test('what is close ahead comes first, then what holds, the newest warning before the older', () {
      expect(order(), [3, 5, 2, 4, 1]);
      expect(order(max: 1), [3]);
      expect(order(of: [...signs]..removeAt(2)), [5, 2, 4, 1]);
    });

    test('what the camera reads is not shown twice', () {
      const here = LatLng(0, 0);
      List<SignKind> seen(SignKind kind) => [
        for (final s in signSpotsNear(
          signs,
          me,
          0,
          max: 9,
          warnings: {2: null},
          inSight: [RoadSign(id: -1, kind: kind, at: here)],
        ))
          s.signs.first.kind,
      ];
      expect(seen(SignKind.stop).first, SignKind.stop);
      expect(seen(SignKind.skid).where((k) => k == SignKind.skid), hasLength(1));
      expect(seen(SignKind.giveWay).where((k) => k == SignKind.giveWay), hasLength(1));
    });
  });
}
