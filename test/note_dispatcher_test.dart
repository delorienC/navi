import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/note_dispatcher.dart';
import 'package:navi/logic/note_queue.dart';
import 'package:navi/services/osm_notes_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _a = LatLng(50.0, 10.0);
const _near = LatLng(50.0002, 10.0);
const _far = LatLng(50.01, 10.0);
final _t = DateTime(2026, 12, 21, 14, 5);

DriveNote _note(String id, LatLng at, {NoteKind kind = NoteKind.closure, bool ended = false}) =>
    DriveNote(id: id, kind: kind, position: at, time: _t, ended: ended);

Future<void> _wait([int ms = 90]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late List<http.Request> osm;
  late int status; // 0: no network
  late DateTime now;
  late StorageService storage;
  late NoteDispatcher d;

  NoteDispatcher make({Duration retry = const Duration(hours: 1)}) => NoteDispatcher(
        service: OsmNotesService(
          client: MockClient((r) async {
            osm.add(r);
            if (status == 0) throw http.ClientException('offline');
            return http.Response('<osm><note><id>1</id></note></osm>', status);
          }),
          baseUrl: 'https://osm.test',
        ),
        storage: storage,
        now: () => now,
        delay: const Duration(milliseconds: 30),
        retryEvery: retry,
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    osm = [];
    status = 200;
    now = _t;
    storage = StorageService();
    d = make()..newDrive(allowed: true);
  });

  tearDown(() => d.dispose());

  test('a note goes out once, after the pause, not before', () async {
    d.sync([_note('r1', _a)]);
    expect(osm, isEmpty);
    expect(d.pending, 1);
    await _wait();
    expect(osm, hasLength(1));
    expect(osm.single.bodyFields['text'], contains('road closure'));
    d.sync([_note('r1', _a)]);
    await _wait();
    expect(osm, hasLength(1));
  });

  test('without permission nothing is scheduled or sent', () async {
    d.newDrive(allowed: false);
    d.sync([_note('r1', _a)]);
    await _wait();
    expect(d.pending, 0);
    expect(osm, isEmpty);
  });

  test('a note taken back from the list is not sent', () async {
    d.sync([_note('r1', _a)]);
    d.sync([]);
    await _wait();
    expect(osm, isEmpty);
  });

  test('"undo" holds a note back, even if the list still has it', () async {
    d.sync([_note('r1', _a)]);
    d.cancel('r1');
    d.sync([_note('r1', _a)]);
    await _wait();
    expect(osm, isEmpty);
  });

  test('the ending of roadworks after sending changes nothing sent; before sending the newest state goes', () async {
    final n = _note('r1', _a, kind: NoteKind.roadworks);
    d.sync([n]);
    d.sync([_note('r1', _a, kind: NoteKind.roadworks, ended: true)]);
    await _wait();
    expect(osm, hasLength(1));
    expect(osm.single.bodyFields['text'], contains('marked where they end'));
    d.sync([n]);
    await _wait();
    expect(osm, hasLength(1));
  });

  test('the same place of the same kind is sent only once', () async {
    d.sync([_note('r1', _a)]);
    await _wait();
    d.sync([_note('r2', _near)]);
    await _wait();
    expect(osm, hasLength(1));
    d.sync([_note('r3', _far)]);
    await _wait();
    expect(osm, hasLength(2));
  });

  test('what is scheduled when the drive ends still goes out', () async {
    d.sync([_note('r1', _a)]);
    d.endDrive();
    await _wait();
    expect(osm, hasLength(1));
  });

  test('without a network the note waits on the phone and is sent later', () async {
    status = 0;
    d.sync([_note('r1', _a)]);
    await _wait();
    expect(d.queued, 1);
    expect((await storage.noteQueue()), hasLength(1));
    status = 200;
    await d.flush();
    expect(d.queued, 0);
    expect(await storage.noteQueue(), isEmpty);
    expect(osm, hasLength(2));
  });

  test('a queue from an earlier start is sent at the next start', () async {
    await storage.setNoteQueue([
      QueuedNote(kind: NoteKind.closure, position: _a, text: 'x', queuedAt: _t).encode(),
    ]);
    final next = make();
    addTearDown(next.dispose);
    await next.flush();
    expect(osm.single.bodyFields['text'], 'x');
    expect(await storage.noteQueue(), isEmpty);
  });

  test('a note older than 24 hours is dropped, not sent', () async {
    status = 0;
    d.sync([_note('r1', _a)]);
    await _wait();
    now = now.add(const Duration(hours: 25));
    status = 200;
    osm.clear();
    await d.flush();
    expect(osm, isEmpty);
    expect(d.queued, 0);
  });

  test('a refusal (4xx) is dropped at once and never repeated', () async {
    status = 403;
    d.sync([_note('r1', _a)]);
    await _wait();
    expect(d.queued, 0);
    await d.flush();
    expect(osm, hasLength(1));
  });

  test('a server error is kept for later', () async {
    status = 503;
    d.sync([_note('r1', _a)]);
    await _wait();
    expect(d.queued, 1);
  });

  test('the same place is queued once', () async {
    status = 0;
    d.sync([_note('r1', _a)]);
    await _wait();
    d.newDrive(allowed: true);
    d.sync([_note('r9', _near)]);
    await _wait();
    expect(d.queued, 1);
  });

  test('the scheduling is announced once for the hint with "undo"', () async {
    final seen = <String>[];
    d.onScheduled = (n) => seen.add(n.id);
    d.sync([_note('r1', _a)]);
    d.sync([_note('r1', _a)]);
    expect(seen, ['r1']);
  });
}
