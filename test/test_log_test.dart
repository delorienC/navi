import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/test_log.dart';
import 'package:navi/logic/test_log_feed.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/test_log_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

class _Memory implements TestLogStore {
  final texts = <String, String>{};
  @override
  Future<void> append(String file, String text) async => texts[file] = (texts[file] ?? '') + text;
  @override
  Future<List<String>> files() async => texts.keys.toList()..sort();
  @override
  Future<void> delete(String file) async => texts.remove(file);

  List<Map<String, dynamic>> get lines => [
        for (final t in texts.values)
          for (final l in const LineSplitter().convert(t)) jsonDecode(l) as Map<String, dynamic>,
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('nothing is written until the driver switches the test mode on; the choice is kept', () async {
    final store = _Memory();
    final log = TestLog(store);
    await log.load();
    log.add('at');
    await log.written;
    expect(store.texts, isEmpty);
    await log.setOn(true);
    log.add('sentence', {'text': 'Baustelle in 1500 Meter'});
    await log.written;
    expect(store.lines.last['text'], 'Baustelle in 1500 Meter');
    final again = TestLog(store);
    await again.load();
    expect(again.on, isTrue);
  });

  test('old runs go, and deleting removes everything', () async {
    final store = _Memory();
    for (var i = 10; i < 40; i++) {
      store.texts['2026-01-$i.jsonl'] = 'x';
    }
    final log = TestLog(store, () => DateTime(2026, 12, 23, 13));
    await log.setOn(true);
    await log.written;
    expect(store.texts, hasLength(TestLog.maxFiles));
    expect(store.texts.keys, contains('2026-12-23T13-00-00.jsonl'));
    await log.clear();
    expect(await log.hasFiles, isFalse);
  });

  test('a drive is written down: way, limit, banner and what is saved at the start and the end', () async {
    final store = _Memory();
    final log = TestLog(store);
    final speech = FakeSpeech();
    final c = NaviController(
        location: TestLocation(), storage: StorageService(), voice: TestVoice(), speech: speech, keepAwake: TestKeepAwake());
    addTearDown(c.dispose);
    TestLogFeed(c, log);
    await log.setOn(true);
    await c.mic.enable(announce: false);
    var now = DateTime(2026, 12, 23, 13);
    for (var i = 0; i < 20; i++) {
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(LatLng(50 + i * 0.000126, 10), speed: 14, heading: 0, time: now);
    }
    expect(c.free.active, isTrue);
    speech.say('Tempo 70');
    await pumpEventQueue();
    c.applyPosition(const LatLng(50.0026, 10), speed: 14, heading: 0, time: now.add(const Duration(seconds: 1)));
    c.free.end();
    await pumpEventQueue();
    await log.written;
    final events = [for (final l in store.lines) l['e']];
    expect(events, containsAllInOrder(['at', 'drive', 'at', 'banner', 'at', 'drive end']));
    expect(events.where((e) => e == 'saved'), hasLength(2));
    expect(store.lines.firstWhere((l) => l['e'] == 'banner')['text'], contains('70'));
    expect(store.lines.any((l) => l['e'] == 'limit' && l['kmh'] == 70), isTrue);
  });
}
