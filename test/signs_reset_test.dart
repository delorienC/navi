import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/road_reports.dart';
import 'package:navi/logic/signs_reset.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/models.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/signs_backup.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_gate.dart';

import 'support/memory_dir.dart';
import 'support/north_drive.dart';

OwnTrail _trail(double at, int kmh) => OwnTrail(
  sign: kmh,
  kmh: kmh,
  roadClass: RoadClass.rural,
  from: NorthDrive.at(at),
  to: NorthDrive.at(at + 300),
  startedAt: DateTime(2026, 5, 1, 12),
  endedAt: DateTime(2026, 5, 1, 12, 1),
);

/// A phone that has no room for the signs while [full].
class _FullStorage extends StorageService {
  @override
  Future<void> setGame({
    required bool on,
    required List<String> signs,
    required List<String> counted,
    required String day,
    required int points,
  }) async {
    if (full) throw StateError('full');
    await super.setGame(on: on, signs: signs, counted: counted, day: day, points: points);
  }
}

bool full = false;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageService storage;
  const home = Place(name: 'Zuhause', subtitle: '', location: LatLng(50, 10));

  /// Parked after a drive, with one of each marked.
  void parked(Future<void> Function(NaviController c, SignsReset reset, MemoryDir dir) body) {
    northDrive((c, d, a) {
      d.park();
      storage = StorageService();
      final dir = MemoryDir(), reset = SignsReset(c, backup: SignsBackup(dir: dir));
      Object? failed = 'not done';
      Future<void> run() async {
        await storage.setHome(home);
        await storage.addOwnTrail(_trail(5000, 70));
        await storage.changeTownGates(removed: const [], added: [TownGate(NorthDrive.at(6000), 0)]);
        await c.limits.loadMarks();
        c.reports.add(ReportKind.roadworks, NorthDrive.at(7000), kmh: 60, bearing: 0);
        c.reports.endRoadworks(NorthDrive.at(7500));
        c.reports.add(ReportKind.closure, NorthDrive.at(9000));
        await c.game.add([SignKind.stop], NorthDrive.at(8000), 0);
        c.tripInputs.add(TripKind.limit, NorthDrive.at(8000), 0, sign: 70);
        await body(c, reset, dir);
        failed = null;
      }

      run().catchError((Object e, StackTrace s) => failed = '$e\n$s');
      a.flushTimers(timeout: const Duration(minutes: 1), flushPeriodicTimers: false);
      expect(failed, isNull);
    }, storage: _FullStorage.new);
  }

  Future<(int, int, int, int, int)> kept(NaviController c) async => (
    (await storage.ownTrails()).length,
    (await storage.townGates()).length,
    (await c.reports.savedWorks()).length,
    (await storage.game()).signs.length,
    (await storage.tripInputs()).length,
  );

  test('all marks go, on the phone and on the map; everything else stays', () {
    parked((c, reset, dir) async {
      final points = c.game.points;
      expect(await kept(c), (1, 1, 1, 1, 2));
      expect(c.limits.marks, isNotEmpty);
      expect(await reset.savedAt(), isNull);
      expect(await reset.reset(), ResetEnd.done);
      expect(await kept(c), (0, 0, 0, 0, 0));
      expect([...c.limits.marks, ...c.limits.townGates, ...c.game.signs, ...c.tripInputs.entries], isEmpty);
      expect(c.reports.all.single.kind, ReportKind.closure);
      expect((c.game.on, c.game.points), (true, points));
      expect((await storage.home())?.name, 'Zuhause');
      expect(await reset.savedAt(), isNotNull);
    });
  });

  test('without a backup nothing is forgotten', () {
    parked((c, reset, dir) async {
      dir.failWrites = true;
      expect(await reset.reset(), ResetEnd.untouched);
      expect(await kept(c), (1, 1, 1, 1, 2));
    });
  });

  test('a backup that cannot be read is put aside', () {
    parked((c, reset, dir) async {
      dir.files['signs.json'] = 'broken';
      expect(await reset.reset(), ResetEnd.done);
      expect(dir.files['signs_unreadable.json'], 'broken');
      expect(await reset.bringBack(), isTrue);
      expect((await kept(c)).$1, 1);
    });
  });

  test('forgetting twice keeps both in the backup; bringing back adds to what is marked by now', () {
    parked((c, reset, dir) async {
      expect(await reset.reset(), ResetEnd.done);
      await storage.addOwnTrail(_trail(12000, 50));
      await c.game.add([SignKind.stop], NorthDrive.at(13000), 0);
      expect(await reset.reset(), ResetEnd.done);
      expect(await reset.reset(), ResetEnd.done, reason: 'nothing marked: the backup stays as it is');

      await storage.addOwnTrail(_trail(5000, 30)); // the same place, by now another limit
      await c.game.add([SignKind.stop, SignKind.priority], NorthDrive.at(8010), 0);
      expect(await reset.bringBack(), isTrue);
      final trails = {for (final t in await storage.ownTrails()) t.from: t.kmh};
      expect(trails, {NorthDrive.at(5000): 30, NorthDrive.at(12000): 50});
      expect(c.game.signs.map((s) => s.kind), unorderedEquals([SignKind.stop, SignKind.stop, SignKind.priority]));
      expect({for (final s in c.game.signs) s.id}, hasLength(3));
      expect((await kept(c)).$2, 1);
      final works = c.reports.all.firstWhere((r) => r.kind == ReportKind.roadworks);
      expect((works.kmh, works.end), (60, NorthDrive.at(7500)));
      expect(dir.files, isEmpty);
      expect(await reset.bringBack(), isFalse);
    });
  });

  test('a backup that cannot be read stays', () {
    parked((c, reset, dir) async {
      dir.files['signs.json'] = '{"version":2}';
      expect(await reset.bringBack(), isFalse);
      expect(dir.files, hasLength(1));
    });
  });

  test('what could not be saved keeps the backup', () {
    parked((c, reset, dir) async {
      final ids = {for (final s in c.game.signs) s.id};
      expect(await reset.reset(), ResetEnd.done);
      full = true;
      expect(await reset.bringBack(), isFalse);
      expect(dir.files, hasLength(1));
      full = false;
      expect(await reset.bringBack(), isTrue);
      expect(dir.files, isEmpty);
      expect({for (final s in c.game.signs) s.id}, ids, reason: 'the old numbers');
    });
  });

  test('not on a drive', () {
    northDrive((c, d, a) {
      final dir = MemoryDir(), reset = SignsReset(c, backup: SignsBackup(dir: dir));
      ResetEnd? done;
      reset.reset().then((v) => done = v);
      a.flushMicrotasks();
      expect((reset.allowed, done, dir.files.isEmpty), (false, ResetEnd.untouched, true));
      d.park();
      expect(reset.allowed, isTrue);
    });
  });
}
