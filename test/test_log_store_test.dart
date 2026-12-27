import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/test_log_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const device = MethodChannel('navi/device');
  late Directory root, internal, shared;
  int? sdk;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('testlog');
    internal = Directory('${root.path}/internal/testlog');
    shared = Directory('${root.path}/shared/testlog');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(device, (_) async => sdk);
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(device, null);
    await root.delete(recursive: true);
  });

  DiskTestLogStore disk() => DiskTestLogStore(
      support: () async => Directory('${root.path}/internal'), shared: () async => Directory('${root.path}/shared'));

  void put(Directory dir, String name, String text) =>
      File('${dir.path}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
  String? read(Directory dir, String name) {
    final f = File('${dir.path}/$name');
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  for (final (version, open) in const [(24, false), (29, false), (null, false), (30, true), (35, true)]) {
    test('Android SDK $version writes into the ${open ? 'shared' : 'internal'} folder', () async {
      sdk = version;
      await disk().append('a.jsonl', 'x');
      expect(read(open ? shared : internal, 'a.jsonl'), 'x');
      expect(read(open ? internal : shared, 'a.jsonl'), isNull);
    });
  }

  test('without the channel the internal folder is used', () async {
    messenger.setMockMethodCallHandler(device, null);
    await disk().append('a.jsonl', 'x');
    expect(read(internal, 'a.jsonl'), 'x');
  });

  test('old Android: logs in the shared folder are moved, then listed and deleted', () async {
    sdk = 29;
    put(shared, 'a.jsonl', 'one');
    put(shared, 'b.jsonl', 'two');
    final store = disk();
    expect(await store.files(), ['a.jsonl', 'b.jsonl']);
    expect([read(internal, 'a.jsonl'), read(internal, 'b.jsonl')], ['one', 'two']);
    expect(shared.listSync(), isEmpty);
    await store.delete('a.jsonl');
    expect(await store.files(), ['b.jsonl']);
    expect(File('${root.path}/internal/testlog-move.tmp').existsSync(), isFalse);
  });

  test('old Android: a log that cannot be copied keeps its original, listed and deletable', () async {
    sdk = 29;
    put(shared, 'a.jsonl', 'one');
    Directory('${root.path}/internal/testlog-move.tmp').createSync(recursive: true); // blocks the copy
    final store = disk();
    expect(await store.files(), ['a.jsonl']);
    expect(read(shared, 'a.jsonl'), 'one');
    await store.delete('a.jsonl');
    expect(await store.files(), isEmpty);
  });

  test('a different file of the same name is not overwritten and the original not lost', () async {
    sdk = 29;
    put(shared, 'a.jsonl', 'old');
    put(internal, 'a.jsonl', 'other');
    final store = disk();
    expect(await store.files(), ['a.jsonl']);
    expect([read(shared, 'a.jsonl'), read(internal, 'a.jsonl')], ['old', 'other']);
    await store.delete('a.jsonl');
    expect(await store.files(), isEmpty);
  });

  test('from Android 11 nothing is moved; internal logs are still listed and deletable', () async {
    sdk = 30;
    put(shared, 'a.jsonl', 'one');
    put(internal, 'b.jsonl', 'two');
    final store = disk();
    expect(await store.files(), ['a.jsonl', 'b.jsonl']);
    expect(read(shared, 'a.jsonl'), 'one');
    await store.delete('b.jsonl');
    expect(await store.files(), ['a.jsonl']);
  });
}
