import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trail_cover.dart';
import 'package:navi/models.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;

/// A storage whose first deletion fails.
class _FailsOnce extends StorageService {
  bool failed = false;

  @override
  Future<void> dropOwnTrail(OwnTrail trail) async {
    if (!failed) {
      failed = true;
      throw StateError('full');
    }
    return super.dropOwnTrail(trail);
  }
}

LatLng _at(double m, {double east = 0}) => LatLng(50 + m * _metre, 10.0 + east * _metre / 0.6428);

OwnTrail _trail(int kmh, double from, double to, {double east = 0, bool back = false}) {
  final a = back ? to : from, b = back ? from : to;
  return OwnTrail(
    sign: kmh,
    kmh: kmh,
    roadClass: RoadClass.rural,
    from: _at(a, east: east),
    to: _at(b, east: east),
    startedAt: DateTime(2026, 12, 20),
    endedAt: DateTime(2026, 12, 20),
    path: [for (var m = from; m <= to; m += 50) _at(back ? from + to - m : m, east: east)],
  );
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 40));

void main() {
  late StorageService storage;
  late SpeedWatch watch;
  late RouteResult route;
  late DateTime now;
  var replaced = <int>[];

  Future<void> start(List<OwnTrail> trails, {bool keepPrefs = false, StorageService? on}) async {
    if (!keepPrefs) SharedPreferences.setMockInitialValues({});
    storage = on ?? StorageService();
    for (final t in trails) {
      await storage.addOwnTrail(t);
    }
    replaced = [];
    now = DateTime(2026, 12, 22, 10);
    route = RoutingService.parseOsrm(osrmNorth(end: 50.045), TravelMode.car).first;
    watch = SpeedWatch(
      OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      storage: storage,
      now: () => now,
      onReplaced: replaced.add,
    );
    await watch.loadMarks();
    watch.start(route);
    await _settle();
  }

  tearDown(() => watch.dispose());

  /// Drives north in steps of 14 m from [from] to [to].
  Future<void> drive(double from, double to) async {
    for (var m = from; m <= to; m += 14) {
      now = now.add(const Duration(seconds: 1));
      watch.update(_at(m), 0, 14, along: m);
    }
    await _settle();
  }

  Future<List<OwnTrail>> stored() => storage.ownTrails();
  String span(OwnTrail t) =>
      '${t.kmh}:${(distanceMeters(_at(0), t.from!)).round()}-${distanceMeters(_at(0), t.to!).round()}';

  group('a new limit replaces the remembered ones on the stretch driven', () {
    test('50 and 30 remembered, "Tempo 70" and driven through: both are gone', () async {
      await start([_trail(50, 500, 800), _trail(30, 800, 1100)]);
      await drive(300, 450);
      watch.tapSign(70);
      await drive(450, 1250);
      expect((await stored()).where((t) => t.kmh == 50 || t.kmh == 30), isEmpty);
      expect(watch.marks.where((m) => m.kmh == 50 || m.kmh == 30), isEmpty);
      expect(watch.remembered, isEmpty);
      expect(replaced, isNotEmpty);
    });

    test('a change that cannot be written does not stop the ones after it', () async {
      final storage = _FailsOnce();
      await start([_trail(50, 500, 800), _trail(30, 800, 1100)], on: storage);
      await drive(300, 450);
      watch.tapSign(70);
      await drive(450, 1250);
      expect(storage.failed, isTrue);
      expect((await stored()).where((t) => t.kmh == 30), isEmpty);
    });

    test('the same value said again is a confirmation: one mark, it stays where it is', () async {
      await start([_trail(70, 500, 1500)]);
      await drive(300, 440);
      watch.tapSign(50);
      await drive(454, 700);
      watch.tapSign(70); // in the middle of the 70 of the last drive
      for (var m = 714.0; m < 1300; m += 56) {
        await drive(m, m + 42);
        final marks = watch.marks.where((x) => x.kmh == 70).toList();
        expect(marks, hasLength(1), reason: 'at $m');
        expect(distanceMeters(marks.single.at, _at(700)), lessThan(40), reason: 'at $m');
      }
      watch.release();
      await _settle();
      expect((await stored()).where((t) => t.kmh == 70), hasLength(1));
      expect(distanceMeters((await stored()).firstWhere((t) => t.kmh == 70).to!, _at(1500)), lessThan(2));
    });

    test('another value: no sign of the old one runs along behind the car', () async {
      await start([_trail(70, 500, 1500)]);
      await drive(300, 700);
      watch.tapSign(50);
      for (var m = 700.0; m < 1300; m += 56) {
        await drive(m, m + 42);
        for (final mark in watch.marks.where((x) => x.kmh == 70)) {
          expect(distanceMeters(mark.at, _at(500)), lessThan(2), reason: 'at $m');
        }
      }
    });

    test('what is not driven stays, so does the other direction and a side road', () async {
      await start([
        _trail(50, 500, 800),
        _trail(40, 1500, 1700), // not driven yet
        _trail(60, 600, 1000, back: true), // the other direction
        _trail(30, 700, 900, east: 400), // a road elsewhere
      ]);
      await drive(300, 450);
      watch.tapSign(70);
      await drive(450, 1250);
      final left = (await stored()).map((t) => t.kmh).toList()..sort();
      expect(left, [30, 40, 60]);
    });

    test('a stretch only partly driven keeps its rest', () async {
      await start([_trail(50, 500, 800)]);
      await drive(300, 650);
      watch.tapSign(70);
      await drive(650, 1000);
      final fifty = (await stored()).singleWhere((t) => t.kmh == 50);
      expect(span(fifty), matches(RegExp(r'^50:500-6[3-5]\d$')));
    });

    test('the part before the new limit keeps its value, the part after is driven', () async {
      await start([_trail(50, 500, 1100)]);
      await drive(300, 700);
      watch.tapSign(70);
      await drive(700, 900);
      final parts = (await stored()).where((t) => t.kmh == 50).map(span).toList();
      expect(parts.length, 2, reason: 'the 50 before and the 50 after the new stretch');
    });

    test('"zurück" right after setting it loses nothing', () async {
      await start([_trail(50, 500, 800), _trail(30, 800, 1100)]);
      await drive(300, 790);
      watch.tapSign(70);
      await drive(790, 820);
      watch.restoreReplaced();
      watch.release();
      await _settle();
      expect((await stored()).map((t) => t.kmh).where((k) => k != 70).toList()..sort(), [30, 50]);
      expect(replaced, isEmpty);
    });

    test('"zurück" after it was driven brings the old ones back', () async {
      await start([_trail(50, 500, 800), _trail(30, 800, 1100)]);
      await drive(300, 450);
      watch.tapSign(70);
      await drive(450, 1250);
      expect((await stored()).where((t) => t.kmh == 50 || t.kmh == 30), isEmpty);
      watch.restoreReplaced();
      await _settle();
      expect((await stored()).map((t) => t.kmh).toList()..sort(), [30, 50]);
    });

    test('their hints and changes no longer come while driving on', () async {
      await start([_trail(50, 500, 800), _trail(30, 800, 1100)]);
      await drive(300, 450);
      expect(watch.remembered, isNotEmpty);
      watch.tapSign(70);
      await drive(450, 1250);
      expect(watch.remembered, isEmpty, reason: 'nothing left to hint or to switch to');
    });

    test('nothing remembered on the stretch: nothing is replaced and nothing is announced', () async {
      await start([_trail(50, 2000, 2300)]);
      await drive(300, 450);
      watch.tapSign(70);
      await drive(450, 800);
      expect(replaced, isEmpty);
      expect((await stored()).where((t) => t.kmh == 50), hasLength(1));
    });

    test('a town stretch (50 from a saved town border) is not replaced', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService().setTownGates([TownGate(_at(500), 0)]);
      await start([_trail(50, 500, 800)], keepPrefs: true);
      await drive(300, 450);
      watch.tapSign(70);
      await drive(450, 1000);
      expect((await stored()).where((t) => t.kmh == 50), hasLength(1));
    });

    test('a limit that came from memory replaces nothing', () async {
      await start([_trail(50, 500, 800), _trail(30, 600, 700)]);
      await drive(300, 900);
      expect((await stored()).length, 2);
    });
  });

  group('TrailCover', () {
    test('an untouched stretch gives null, a covered one gives nothing left', () {
      final fresh = [_at(0), _at(500)];
      expect(TrailCover.remnants(_trail(50, 800, 900), fresh), isNull);
      expect(TrailCover.remnants(_trail(50, 100, 300), fresh), isEmpty);
    });

    test('a parallel road 100 m aside is not covered', () {
      expect(TrailCover.remnants(_trail(50, 100, 300, east: 100), [_at(0), _at(500)]), isNull);
    });

    test('the other direction is not covered', () {
      expect(TrailCover.remnants(_trail(50, 100, 300, back: true), [_at(0), _at(500)]), isNull);
    });
  });
}
