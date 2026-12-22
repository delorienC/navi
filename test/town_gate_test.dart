import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10.0);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  late StorageService storage;
  late SpeedWatch watch;
  late RouteResult route;
  var now = DateTime(2026, 12, 22, 9);

  // No network at all: the borders work from the phone.
  SpeedWatch build() => SpeedWatch(
        OverpassService(
            client: MockClient((_) async => jsonResponse({'remark': 'runtime error'})),
            wait: (_) async {}),
        storage: storage,
        now: () => now,
      );

  void fix(double m, {double? heading = 0}) => watch.update(_at(m), heading, 14, along: m);

  /// Two fixes close to the place, as the phone delivers them.
  void pass(double m, {double? heading = 0}) {
    fix(m - 10, heading: heading);
    fix(m, heading: heading);
  }

  Future<void> nextDrive() async {
    await _settle();
    watch.stop();
    watch = build();
    watch.start(route);
    await watch.loadMarks();
    await _settle();
  }

  setUp(() async {
    now = DateTime(2026, 12, 22, 9);
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    route = RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first;
    watch = build();
    watch.start(route);
    await _settle();
  });

  tearDown(() => watch.dispose());

  group('a border is kept for the next drive', () {
    test('"Ortschaft" saves the border with the direction into the town', () async {
      fix(300);
      watch.startTown();
      expect(watch.townGates, hasLength(1));
      expect(watch.townGates.single.inward, closeTo(0, 0.5));
      expect((await storage.townGates()).single.inward, closeTo(0, 0.5));
    });

    test('"Ortschaft Ende" saves the border with the direction against the drive', () async {
      fix(900);
      watch.endTown();
      expect(watch.townGates.single.inward, closeTo(180, 0.5));
    });

    test('a new border of the same road at the same place replaces the old one', () async {
      fix(300);
      watch.startTown();
      fix(320);
      watch.startTown();
      expect(watch.townGates, hasLength(1));
      fix(500);
      watch.startTown();
      expect(watch.townGates, hasLength(2));
    });
  });

  group('the town begins and ends by itself', () {
    setUp(() async {
      fix(300);
      watch.startTown(); // into the town at 300
      fix(900);
      watch.endTown(); // out of it at 900
      await nextDrive();
    });

    test('the same way again: begins at 300, ends at 900, silent', () async {
      pass(250);
      expect(watch.inTown, isFalse, reason: 'the border is at 300, not yet');
      pass(300);
      expect(watch.inTown, isTrue);
      expect(watch.own.sign, 50);
      expect(watch.shownLimit, 50);
      pass(900);
      expect(watch.inTown, isFalse);
      expect(watch.own.active, isFalse);
      expect(watch.showsLiftSign, isTrue);
    });

    test('the way back: the end is the beginning and the beginning is the end', () async {
      pass(900, heading: 180);
      expect(watch.inTown, isTrue);
      expect(watch.shownLimit, 50);
      pass(300, heading: 180);
      expect(watch.inTown, isFalse);
      expect(watch.own.active, isFalse);
    });

    test('the town survives a turn inside it', () async {
      pass(300);
      expect(watch.inTown, isTrue);
      watch.onRouteState(offRoute: true);
      expect(watch.inTown, isTrue);
      expect(watch.own.sign, 50);
    });

    test('another route through the town, same border: same result', () async {
      watch.start(RoutingService.parseOsrm(osrmNorth(ref: 'B 3'), TravelMode.car).first);
      pass(300);
      expect(watch.inTown, isTrue);
    });

    test('a side street at the border does not count', () async {
      pass(300, heading: 90);
      expect(watch.inTown, isFalse);
    });

    test('without a heading nothing happens', () async {
      pass(300, heading: null);
      expect(watch.inTown, isFalse);
    });

    test('one single fix near the border (a GPS jump) does not count', () async {
      fix(150);
      fix(300);
      fix(150);
      expect(watch.inTown, isFalse);
    });

    test('a pass counts once, and again after the car was far away', () async {
      pass(300);
      expect(watch.inTown, isTrue);
      watch.restoreTown((town: false, sign: null, gates: watch.townGates));
      pass(300);
      expect(watch.inTown, isFalse, reason: 'still the same pass');
      fix(600);
      pass(300);
      expect(watch.inTown, isTrue);
    });

    test('a limit set just before the border stays on top', () async {
      fix(280);
      watch.tapSign(30);
      pass(300);
      expect(watch.inTown, isTrue);
      expect(watch.own.sign, 30);
      expect(watch.shownLimit, 30);
    });

    test('a limit set long before the border gives way to the 50', () async {
      fix(100);
      watch.tapSign(100);
      now = now.add(const Duration(seconds: 11));
      pass(300);
      expect(watch.own.sign, 50);
    });

    test('the change is counted, so the screen can show it once', () async {
      final before = watch.autoTownId;
      pass(300);
      expect(watch.autoTownId, before + 1);
      expect(watch.autoTownStarted, isTrue);
      expect(watch.autoTownStartedNow, isTrue);
      expect(watch.autoTownEndedNow, isFalse);
      pass(900);
      expect(watch.autoTownId, before + 2);
      expect(watch.autoTownStarted, isFalse);
      expect(watch.autoTownStartedNow, isFalse);
      expect(watch.autoTownEndedNow, isTrue);
    });

    test('an old saved stretch of 50 does not disturb the state', () async {
      pass(300);
      expect(watch.marks.where((m) => m.kmh == 50 || m.kmh < 0), isEmpty,
          reason: 'the border sign shows it');
      pass(900);
      expect(watch.own.active, isFalse);
    });
  });

  group('zurück', () {
    test('takes the saved border away again', () async {
      fix(300);
      final before = watch.townState;
      watch.startTown();
      expect(watch.townGates, hasLength(1));
      watch.restoreTown(before);
      expect(watch.townGates, isEmpty);
      expect(await storage.townGates(), isEmpty);
    });

    test('brings back the border it had replaced', () async {
      fix(300);
      watch.startTown();
      fix(320);
      final before = watch.townState;
      watch.startTown();
      watch.restoreTown(before);
      expect(watch.townGates.single.at.latitude, closeTo(_at(300).latitude, 1e-5));
    });
  });

  group('the border itself', () {
    test('the direction decides which way is into the town', () {
      const g = TownGate(LatLng(50, 10), 0);
      expect(g.entering(10), isTrue);
      expect(g.entering(180), isFalse);
      expect(g.entering(null), isTrue);
    });

    test('is stored and read again', () {
      const g = TownGate(LatLng(50.1, 10.2), 123);
      final back = TownGate.decode(g.encode())!;
      expect(back.at, g.at);
      expect(back.inward, 123);
      expect(TownGate.decode('x'), isNull);
    });
  });
}
