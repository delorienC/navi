import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/test_log.dart';
import 'package:navi/logic/test_log_feed.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/error_trace.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/road_data/road_library.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/test_log_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';
import 'support/pack_writer.dart';

class _Memory implements TestLogStore {
  String text = '';
  @override
  Future<void> append(String file, String more) async => text += more;
  @override
  Future<List<String>> files() async => [];
  @override
  Future<void> delete(String file) async {}

  List<String> get errors => [
    for (final l in text.split('\n'))
      if (l.contains('"e":"error"')) l,
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late _Memory store;
  late TestLog log;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('navi_trace');
    store = _Memory();
    log = TestLog(store);
    ErrorTrace.reset();
    ErrorTrace.sink = log.error;
  });
  tearDown(() {
    ErrorTrace.reset();
    tmp.deleteSync(recursive: true);
  });

  OfflineRouter router(String path) => OfflineRouter(() async => [path]);

  /// A file that is no road file at all.
  String foreign() {
    final path = '${tmp.path}/foreign.pack';
    File(path).writeAsStringSync('not a road file');
    return path;
  }

  /// A road file whose head is fine but whose roads are garbage.
  String broken() {
    final path = '${tmp.path}/broken.pack';
    writePack(path, const [
      TestWay(1, [(0, 0), (1000, 0)]),
    ]);
    final bytes = File(path).readAsBytesSync();
    final head = bytes.buffer.asByteData().getUint32(8, Endian.little);
    final count = bytes.buffer.asByteData().getUint32(12 + head, Endian.little);
    File(path).writeAsBytesSync(bytes..fillRange(16 + head + count * 16, bytes.length, 255));
    return path;
  }

  Future<void> route(String path) => router(path).route(at(0, 0), at(900, 0));

  test('a file that is no road file gives exactly one line, without places or the error text', () async {
    await log.setOn(true);
    final path = foreign();
    await route(path);
    await route(path);
    await log.written;
    expect(store.errors, hasLength(1));
    expect(store.errors.single, contains('"where":"road file","kind":"FormatException"'));
    expect(store.errors.single, isNot(contains('no road pack')));
    expect(store.errors.single, isNot(contains('50.0')));
    expect(store.errors.single, isNot(contains(tmp.path)));
  });

  test('a damaged head of a road file is noted, too', () async {
    await log.setOn(true);
    final path = broken(), bytes = File(path).readAsBytesSync();
    File(path).writeAsBytesSync(bytes..fillRange(12, 20, 0));
    await route(path);
    await log.written;
    expect(store.errors.single, contains('"where":"road file head"'));
  });

  test('damaged roads are noted for every way of calculating', () async {
    await log.setOn(true);
    final r = router(broken()), from = at(0, 0), to = at(900, 0);
    await r.route(from, to);
    await r.wished(from, to, RouteWish.plain);
    expect(await r.options(from, to).toList(), isEmpty);
    await r.toEach(from, [
      [to],
    ]);
    await log.written;
    final places = [for (final l in store.errors) RegExp('"where":"([^"]+)"').firstMatch(l)![1]];
    expect(places, [
      'route without network',
      'wished routes without network',
      'routes to choose without network',
      'ways to places without network',
    ]);
  });

  test('nothing is written while the log is off; switched on, the next failure is', () async {
    final path = foreign();
    await route(path);
    await log.written;
    expect(store.text, isEmpty);
    await log.setOn(true);
    await route(path);
    await log.written;
    expect(store.errors, hasLength(1));
  });

  test('a folder of road files that cannot be read is noted', () async {
    await log.setOn(true);
    await RoadLibrary(folder: () async => throw const FileSystemException('gone'), bundled: () async => null).paths();
    await log.written;
    expect(store.errors.single, contains('"where":"road file list","kind":"FileSystemException"'));
  });

  test('the log of the app takes the errors', () async {
    ErrorTrace.reset();
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
    );
    addTearDown(c.dispose);
    TestLogFeed(c, log);
    await log.setOn(true);
    ErrorTrace.note('somewhere', StateError('at 50.0, 9.0'));
    await log.written;
    expect(store.errors.single, contains('"kind":"StateError"'));
    expect(store.errors.single, isNot(contains('50.0')));
  });
}
