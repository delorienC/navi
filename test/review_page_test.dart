import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/widgets/review_gate.dart';
import 'package:navi/widgets/review_menu_entry.dart';
import 'package:navi/widgets/review_page.dart';
import 'package:navi/widgets/trip_score_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _here = LatLng(50, 10);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The map's stack with the gate and the points window, standing at [_here]
/// with two signs reported; the drive has not ended yet.
Future<void> _run(WidgetTester tester, Future<void> Function(NaviController c) body,
    {Size size = const Size(375, 667), double textScale = 1}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    final c = NaviController(
        location: TestLocation(),
        storage: StorageService(),
        voice: TestVoice(),
        speech: FakeSpeech(),
        keepAwake: TestKeepAwake());
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!),
      home: Scaffold(body: Stack(children: [TripScoreWindow.of(c), ReviewGate(c)])),
    ));
    await c.game.setOn(true);
    await c.game.add([SignKind.stop], _here, 0);
    await c.game.add([SignKind.zebra], const LatLng(50.001, 10), 0);
    await _settle(tester);
    await body(c);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    await tester.pump(const Duration(minutes: 11));
  }, () => MockClient((_) async => http.Response('', 404)));
}

Future<void> _end(WidgetTester tester, NaviController c) async {
  c.game.endTrip();
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await _settle(tester);
}

void main() {
  testWidgets('the end of a drive asks to check first, the points come after', (tester) async {
    await _run(tester, (c) async {
      await _end(tester, c);
      expect(find.text('Fahrt beendet. 2 Einträge prüfen.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      await _tap(tester, 'Später');
      expect(find.byType(ReviewPage), findsNothing);
      expect(find.text('Heute'), findsOneWidget);
      expect(reviewMenuEntries(c).single.note, '2 noch ungeprüft');
    });
  });

  testWidgets('confirm and delete on the page, then the points', (tester) async {
    await _run(tester, (c) async {
      await _end(tester, c);
      await _tap(tester, 'Prüfen');
      expect(find.text('1 von 2'), findsOneWidget);
      await _tap(tester, 'Stimmt');
      expect(find.text('2 von 2'), findsOneWidget);
      await _tap(tester, 'Löschen');
      // The deleted one can still be taken back until the page is closed.
      expect(find.text('Rückgängig'), findsOneWidget);
      await _tap(tester, 'Fertig');
      expect(find.byType(ReviewPage), findsNothing);
      expect(c.game.signs.map((s) => s.kind), [SignKind.stop]);
      expect(c.tripInputs.entries, isEmpty);
      expect(find.text('1 Punkt'), findsOneWidget);
      expect(reviewMenuEntries(c), isEmpty);
    });
  });

  testWidgets('driving off closes the page after 2 s and keeps the entries', (tester) async {
    await _run(tester, (c) async {
      c.tripInputs.want(true);
      c.applyPosition(_here);
      await _settle(tester);
      expect(find.byType(ReviewPage), findsOneWidget);
      c.applyPosition(_here, speed: 10);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.byType(ReviewPage), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.byType(ReviewPage), findsNothing);
      expect(find.textContaining('Prüfen bleibt gespeichert'), findsOneWidget);
      expect(c.tripInputs.entries.length, 2);
      // While driving the menu does not open it.
      c.tripInputs.want(true);
      await _settle(tester);
      expect(find.byType(ReviewPage), findsNothing);
    });
  });

  for (final size in const [Size(375, 667), Size(760, 360)]) {
    testWidgets('move by finger and choose again at $size with large text', (tester) async {
      await _run(tester, size: size, textScale: 1.3, (c) async {
        await _end(tester, c);
        await _tap(tester, 'Prüfen');
        await tester.ensureVisible(find.text('Verschieben'));
        await _tap(tester, 'Verschieben');
        await tester.drag(find.byKey(const ValueKey('move-handle')), const Offset(40, 30), touchSlopX: 0, touchSlopY: 0);
        await _settle(tester);
        await tester.ensureVisible(find.text('Hier'));
        await _tap(tester, 'Hier');
        expect(distanceMeters(c.game.signs.first.at, _here), greaterThan(5));

        await tester.ensureVisible(find.text('Falsch verstanden'));
        await _tap(tester, 'Falsch verstanden');
        expect(find.text('Was war es?'), findsOneWidget);
        await tester.scrollUntilVisible(find.byKey(const ValueKey('choice-Kinder')), 100,
            scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(find.byKey(const ValueKey('choice-Kinder')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('choice-Kinder')));
        await _settle(tester);
        expect(c.game.signs.first.kind, SignKind.children);
        await _tap(tester, 'Alle');
        await _tap(tester, 'Alle stimmen (1)');
        expect(find.byType(ReviewPage), findsNothing);
        expect(c.tripInputs.entries.where((e) => e.kind == TripKind.sign), isEmpty);
      });
    });
  }
}
