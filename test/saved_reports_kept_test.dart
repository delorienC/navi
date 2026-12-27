import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/road_reports.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _here = LatLng(1, 1), _there = LatLng(2, 2);

/// A storage whose reading takes until [gate] opens, or fails.
class _SlowStorage extends StorageService {
  Completer<void>? gate;
  bool readFails = false, writeFails = false;

  @override
  Future<List<String>> roadReportsRaw() async {
    await gate?.future;
    if (readFails) throw StateError('unreadable');
    return super.roadReportsRaw();
  }

  @override
  Future<void> setRoadReports(List<String> encoded) async {
    if (writeFails) throw StateError('full');
    return super.setRoadReports(encoded);
  }

  @override
  Future<List<TownGate>> townGates() async {
    final gates = await super.townGates();
    await gate?.future;
    return gates;
  }
}

RoadReport _works(String id, {LatLng at = _here, LatLng? end, DateTime? made}) => RoadReport(
  id: id,
  kind: ReportKind.roadworks,
  position: at,
  madeAt: made ?? DateTime(2026, 12, 20),
  kmh: 60,
  end: end,
);

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _SlowStorage storage;
  final now = DateTime(2026, 12, 27, 9);
  RoadReports reports() => RoadReports(storage: storage, now: () => now);
  Future<List<String>> saved() => StorageService().roadReportsRaw();
  Future<Set<String>> savedIds() async => {for (final r in await saved()) ?RoadReport.decode(r)?.id};

  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> store(List<String> raw) async {
    storage = _SlowStorage();
    await storage.setRoadReports(raw);
  }

  test('new roadworks before anything was loaded keep the saved ones', () async {
    await store([_works('old', end: _there).encode()]);
    final r = reports()..add(ReportKind.roadworks, _there);
    await _settle();
    expect(await savedIds(), {'old', r.all.last.id});
    expect(r.all.length, 2);
  });

  test('a report made while loading stays, one lifted meanwhile does not come back', () async {
    await store([_works('old', end: _there).encode(), _works('gone', end: _there).encode()]);
    storage.gate = Completer();
    final r = reports();
    final loading = r.load();
    final fresh = r.add(ReportKind.closure, _there);
    r.restore(_works('gone', end: _there));
    r.remove('gone');
    storage.gate!.complete();
    await loading;
    await _settle();
    expect({for (final x in r.all) x.id}, {'old', fresh.id});
    expect(await savedIds(), {'old', fresh.id});
  });

  test('if the saved reports cannot be read they are not overwritten, the new one follows later', () async {
    await store([_works('old', end: _there).encode()]);
    storage.readFails = true;
    final r = reports();
    final first = r.add(ReportKind.closure, _there);
    await _settle();
    expect(await savedIds(), {'old'});
    storage.readFails = false;
    final second = r.add(ReportKind.jam, _there);
    await _settle();
    expect(await savedIds(), {'old', first.id, second.id});
  });

  test('an entry that cannot be read is written back as it was', () async {
    await store(['{"new":"format"}']);
    reports().add(ReportKind.roadworks, _here);
    await _settle();
    expect(await saved(), contains('{"new":"format"}'));
    expect((await saved()).length, 2);
  });

  test('open roadworks of an earlier drive are ended where they began', () async {
    await store([_works('old').encode()]);
    final loaded = reports();
    await loaded.load();
    expect(loaded.openRoadworks, isNull, reason: '"Baustelle" here must not change the old ones');
    expect(loaded.all.single.end, _here);
    loaded.endRoadworks(_there);
    expect(loaded.all.single.end, _here, reason: 'no stretch across the country');
    loaded.add(ReportKind.roadworks, _there);
    expect(loaded.all.map((x) => x.id).first, 'old');
    expect(loaded.all.length, 2);

    final early = reports()..add(ReportKind.roadworks, _there);
    await early.load();
    expect(early.all.where((x) => x.open).length, 1);
    expect(early.all.first.id, 'old');
  });

  test('a save that fails does not stop the next one', () async {
    await store([]);
    final r = reports();
    storage.writeFails = true;
    r.add(ReportKind.closure, _here);
    await _settle();
    storage.writeFails = false;
    r.add(ReportKind.jam, _there);
    await _settle();
    expect((await savedIds()).length, 2);
  });

  test('a closure older than an hour goes when the reports are loaded again', () async {
    await store([]);
    var clock = now;
    final r = RoadReports(storage: storage, now: () => clock)..add(ReportKind.closure, _here);
    await r.load();
    expect(r.all, isNotEmpty);
    clock = now.add(const Duration(minutes: 61));
    await r.load();
    expect(r.all, isEmpty);
  });

  test('a town border marked before the saved ones were read deletes none', () async {
    storage = _SlowStorage()..gate = Completer();
    await StorageService().setTownGates([const TownGate(_there, 0)]);
    final w = SpeedWatch(OverpassService(), storage: storage);
    final loading = w.loadMarks();
    await _settle();
    w.replaceGates([const TownGate(_here, 90)]);
    storage.gate!.complete();
    await loading;
    await _settle();
    expect((await StorageService().townGates()).length, 2);
    expect(w.townGates.length, 2);
  });
}
