import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/test_log.dart';
import 'package:navi/logic/test_log_feed.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/test_log_store.dart';
import 'package:navi/texts_test_log.dart';
import 'package:navi/widgets/test_log_entry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';
import 'support/known_roads.dart';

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
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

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
    expect(store.texts, isEmpty);
    expect(log.hasLog, isFalse);
  });

  test('a drive is written down: way, limit, banner and what is saved at the start and the end', () async {
    final store = _Memory();
    final log = TestLog(store);
    final speech = FakeSpeech();
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      speech: speech,
      keepAwake: TestKeepAwake(),
    );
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
    expect(store.lines.firstWhere((l) => l['e'] == 'at')['acc'], 10, reason: 'how sure the GPS was');
    expect(store.lines.firstWhere((l) => l['e'] == 'banner')['text'], contains('70'));
    expect(store.lines.any((l) => l['e'] == 'limit' && l['kmh'] == 70), isTrue);
  });

  test('the signs ahead are written down with the distance that is shown', () async {
    final store = _Memory();
    final log = TestLog(store);
    final speech = FakeSpeech();
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      speech: speech,
      keepAwake: TestKeepAwake(),
    );
    addTearDown(c.dispose);
    TestLogFeed(c, log);
    await log.setOn(true);
    await c.game.setOn(true);
    await c.game.add([SignKind.stop], const LatLng(50.005, 10), 0);
    await c.mic.enable(announce: false);
    var now = DateTime(2026, 12, 23, 13);
    void drive(int from, int to) {
      for (var i = from; i < to; i++) {
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(LatLng(50 + i * 0.000126, 10), speed: 14, heading: 0, time: now);
      }
    }

    drive(0, 20);
    speech.say('Tempo 50 in 300 Meter');
    await pumpEventQueue();
    drive(20, 24);
    await log.written;
    Map<String, dynamic> last(String event) => store.lines.lastWhere((l) => l['e'] == event);
    final left = c.ahead.listed!.left.round();
    expect(left, inInclusiveRange(200, 300));
    expect(last('limit_ahead'), containsPair('m', left));
    expect(last('limit_ahead'), allOf(containsPair('kmh', 50), containsPair('own', true)));
    final metres = distanceMeters(c.me!, const LatLng(50.005, 10)).round();
    expect(last('signs_ahead')['list'], ['stop $metres']);
  });

  testWidgets('the menu switches the test mode, the pill shows it, deleting asks first', (tester) async {
    final store = _Memory();
    final log = TestLog(store);
    await log.load();
    late BuildContext at;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              at = c;
              return TestLogPill(log: log);
            },
          ),
        ),
      ),
    );
    expect(find.text('TEST'), findsNothing);
    expect(testLogMenuEntries(at, log), hasLength(1));
    testLogMenuEntries(at, log).first.onTap();
    await tester.pump();
    await tester.pump();
    expect(find.text('TEST'), findsOneWidget);
    expect(find.textContaining('Mitfahrern'), findsOneWidget);
    await log.setOn(false);
    await tester.pump();
    expect(find.text('TEST'), findsNothing);
    testLogMenuEntries(at, log).last.onTap();
    await tester.pumpAndSettle();
    await tester.tap(find.text(TestLogTexts.deleteConfirmNo));
    await tester.pumpAndSettle();
    expect(store.texts, isNotEmpty);
    testLogMenuEntries(at, log).last.onTap();
    await tester.pumpAndSettle();
    await tester.tap(find.text(TestLogTexts.deleteConfirmYes));
    await tester.pumpAndSettle();
    expect(store.texts, isEmpty);
    expect(testLogMenuEntries(at, log), hasLength(1));
  });
}
