import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/note_text.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _a = LatLng(50.0, 10.0);
const _near = LatLng(50.0002, 10.0); // 22 m from _a
const _far = LatLng(50.01, 10.0);
final _t = DateTime(2026, 12, 21, 14, 5);

RoadReport _report(String id, ReportKind kind, LatLng at, {int? kmh, LatLng? end, DateTime? at0}) =>
    RoadReport(id: id, kind: kind, position: at, madeAt: at0 ?? _t, kmh: kmh, end: end);

void main() {
  late DriveNotes notes;
  setUp(() => notes = DriveNotes());

  group('taking back', () {
    test('switching the own limit off takes back the latest limit entered', () {
      notes.addOwnLimit(_a, const SpeedLimit.kmh(80), const SpeedLimit.kmh(100), _t);
      notes.addOwnLimit(_far, const SpeedLimit.kmh(60), const SpeedLimit.kmh(100), _t.add(const Duration(seconds: 5)));
      notes.forgetLastSpeed();
      expect(notes.list.single.ownKmh, 80);
    });

    test('setting the value of the map takes back the entry at that place', () {
      notes.addOwnLimit(_a, const SpeedLimit.kmh(80), const SpeedLimit.kmh(100), _t);
      notes.addOwnLimit(_near, const SpeedLimit.kmh(100), const SpeedLimit.kmh(100), _t);
      expect(notes.isEmpty, isTrue);
    });
  });

  group('own limits', () {
    test('a limit that differs from the map is collected', () {
      notes.addOwnLimit(_a, const SpeedLimit.kmh(80), const SpeedLimit.kmh(100), _t);
      final n = notes.list.single;
      expect((n.kind, n.ownKmh, n.mapKmh), (NoteKind.speed, 80, 100));
    });

    test('a map with "no limit" counts as a deviation', () {
      notes.addOwnLimit(_a, const SpeedLimit.kmh(120), SpeedLimit.none, _t);
      expect(notes.list.single.mapKmh, isNull);
    });

    test('the same value, unknown or conditional map values and an own "no limit" are not collected', () {
      notes.addOwnLimit(_a, const SpeedLimit.kmh(100), const SpeedLimit.kmh(100), _t);
      notes.addOwnLimit(_a, const SpeedLimit.kmh(80), SpeedLimit.unknown, _t);
      notes.addOwnLimit(_a, const SpeedLimit.kmh(80), const SpeedLimit.kmh(100).asConditional(), _t);
      notes.addOwnLimit(_a, SpeedLimit.none, const SpeedLimit.kmh(100), _t);
      expect(notes.isEmpty, isTrue);
    });

    test('a tapped sign on the watch reaches the list once, a second tap that lifts it does not', () async {
      SharedPreferences.setMockInitialValues({});
      final way = {
        'type': 'way',
        'id': 1,
        'tags': {'highway': 'primary', 'maxspeed': '100'},
        'geometry': [
          for (var i = 0; i <= 10; i++) {'lat': 50.0 + i * 0.0018, 'lon': 10.0},
        ],
      };
      final watch = SpeedWatch(
        OverpassService(
          client: MockClient(
            (_) async => jsonResponse({
              'elements': [way],
            }),
          ),
          wait: (_) async {},
        ),
        storage: StorageService(),
        onOwnSet: (at, own, map, win) => notes.addOwnLimit(at, own, map, _t, win),
      );
      addTearDown(watch.dispose);
      watch.start(RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      watch.update(_a, 0, 20);
      watch.update(_a, 0, 20);
      watch.tapSign(80);
      watch.tapSign(80); // second tap switches the own limit off
      final n = notes.list.single;
      expect((n.ownKmh, n.mapKmh), (80, 100));
    });
  });

  group('reports', () {
    test('roadworks (with limit, ended) and closures are collected, a jam is not', () {
      notes.syncReports([
        _report('1', ReportKind.roadworks, _a, kmh: 60, end: _far),
        _report('2', ReportKind.closure, _far),
        _report('3', ReportKind.jam, const LatLng(51, 11)),
      ], since: _t);
      final list = notes.list;
      expect(list.map((n) => n.kind), [NoteKind.roadworks, NoteKind.closure]);
      expect((list.first.kmh, list.first.ended), (60, true));
    });

    test('reports from before the drive are left out', () {
      notes.syncReports([_report('1', ReportKind.closure, _a, at0: _t.subtract(const Duration(hours: 2)))], since: _t);
      expect(notes.isEmpty, isTrue);
    });

    test('the same report again updates it, a taken back report goes', () {
      notes.syncReports([_report('1', ReportKind.roadworks, _a, kmh: 60)], since: _t);
      notes.syncReports([_report('1', ReportKind.roadworks, _a, kmh: 30, end: _far)], since: _t);
      expect((notes.list.single.kmh, notes.list.single.ended), (30, true));
      notes.forgetReport('1');
      expect(notes.isEmpty, isTrue);
    });
  });

  group('one place counts once', () {
    test('same kind under 50 m is one entry, the newest', () {
      notes.syncReports([_report('1', ReportKind.closure, _a)], since: _t);
      notes.syncReports([_report('2', ReportKind.closure, _near, at0: _t.add(const Duration(minutes: 1)))], since: _t);
      expect(notes.list.single.id, 'r2');
    });

    test('other kinds or farther away stay separate, the list is in driving order', () {
      notes.syncReports([
        _report('2', ReportKind.closure, _far, at0: _t.add(const Duration(minutes: 5))),
        _report('1', ReportKind.roadworks, _a),
      ], since: _t);
      notes.addOwnLimit(_near, const SpeedLimit.kmh(80), const SpeedLimit.kmh(100), _t.add(const Duration(minutes: 2)));
      expect(notes.list.map((n) => n.kind), [NoteKind.roadworks, NoteKind.speed, NoteKind.closure]);
    });
  });

  group('text', () {
    DriveNote note(NoteKind k, {int? own, int? map, int? kmh, bool ended = false}) =>
        DriveNote(id: 'x', kind: k, position: _a, time: _t, ownKmh: own, mapKmh: map, kmh: kmh, ended: ended);

    test('the note says what the driver entered, with time, source and both languages', () {
      final text = noteBody(note(NoteKind.speed, own: 80, map: 100));
      expect(text, contains('80 km/h'));
      expect(text, contains('100'));
      expect(text, contains('[2026-12-21 14:05]'));
      expect(text, contains('A driver entered'));
      expect(text, contains('via Navi (experimentelle App)'));
      expect(noteBody(note(NoteKind.speed, own: 120)), contains('kein Limit / no limit'));
    });

    test('roadworks and closure notes, with and without limit and end', () {
      expect(noteBody(note(NoteKind.roadworks, kmh: 60)), contains('speed limit 60 km/h'));
      expect(noteBody(note(NoteKind.roadworks)), isNot(contains('speed limit')));
      expect(noteBody(note(NoteKind.roadworks, ended: true)), contains('marked where they end'));
      expect(noteBody(note(NoteKind.closure)), contains('road closure'));
    });

    test('a note holds no name and no route, only the entry', () {
      for (final k in NoteKind.values) {
        final text = noteBody(note(k, own: 80, map: 100));
        expect(text, isNot(contains('50.0')));
        expect(text.split('\n'), hasLength(3));
      }
    });
  });
}
