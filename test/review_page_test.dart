import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_camera.dart';
import 'package:navi/widgets/review_gate.dart';
import 'package:navi/widgets/review_menu_entry.dart';
import 'package:navi/widgets/review_page.dart';
import 'package:navi/widgets/review_place.dart';
import 'package:navi/widgets/review_preview.dart';
import 'package:navi/widgets/review_question.dart';
import 'package:navi/widgets/trip_score_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _here = LatLng(50, 10);

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// Pictures without a disk.
class _Pictures extends SignPictures {
  final kept = <String, Uint8List>{};
  @override
  String? save(Uint8List rgba) {
    kept['a'] = rgba;
    return 'a';
  }

  @override
  String savePhoto(Future<Uint8List?> photo) {
    photo.then((p) => kept['b'] = p!);
    return 'b';
  }

  @override
  Future<Uint8List?> read(String name) async => kept[name];
  @override
  Future<void> delete(String name) async => kept.remove(name);
  @override
  Future<void> keepOnly(Set<String> names) async => kept.removeWhere((k, _) => !names.contains(k));
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The map's stack with the gate and the points window, standing at [_here]
/// with two signs reported; the drive has not ended yet.
Future<void> _run(
  WidgetTester tester,
  Future<void> Function(NaviController c) body, {
  Size size = const Size(375, 667),
  double textScale = 1,
  SignPictures? pictures,
}) async {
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
      keepAwake: TestKeepAwake(),
      pictures: pictures,
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: Stack(children: [TripScoreWindow.of(c), ReviewGate(c)])),
      ),
    );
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

/// The button [label] of the question [name].
Finder _button(String name, String label) => find.descendant(
  of: find.ancestor(of: find.text(name), matching: find.byType(ReviewQuestion)),
  matching: find.text(label),
);

Future<void> _answer(WidgetTester tester, String name, String label) async {
  await tester.ensureVisible(_button(name, label));
  await tester.pump();
  await tester.tap(_button(name, label));
  await _settle(tester);
}

bool _active(WidgetTester tester, String name) =>
    tester.widget<ReviewQuestion>(find.ancestor(of: find.text(name), matching: find.byType(ReviewQuestion))).active;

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
      expect(find.text('Fragen zur Fahrt'), findsOneWidget);
      expect(find.text('Tippe bei jeder Frage auf eine Antwort.'), findsOneWidget);
      expect(_active(tester, 'Stopp'), isTrue);
      expect(find.byType(ReviewPreview), findsOneWidget);
      await _answer(tester, 'Stopp', 'Stimmt');
      // It keeps its place, without its buttons; the next one has the map.
      expect(find.text('Geprüft', skipOffstage: false), findsOneWidget);
      expect(_button('Stopp', 'Stimmt'), findsNothing);
      expect(_active(tester, 'Zebrastreifen'), isTrue);
      expect(find.byType(ReviewPreview), findsOneWidget);
      await _answer(tester, 'Zebrastreifen', 'Löschen');
      // The deleted one can still be taken back until the page is closed.
      await _answer(tester, 'Zebrastreifen', 'Rückgängig');
      expect(c.game.signs, hasLength(2));
      await _answer(tester, 'Zebrastreifen', 'Löschen');
      expect(find.text('Rückgängig'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Zebrastreifen\. Gelöscht\.')), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
      await _settle(tester);
      expect(find.text('Alle Fragen beantwortet'), findsOneWidget);
      await _tap(tester, 'Fertig');
      expect(find.byType(ReviewPage), findsNothing);
      expect(c.game.signs.map((s) => s.kind), [SignKind.stop]);
      expect(c.tripInputs.entries.single.checked, isTrue);
      expect(find.text('1 Punkt'), findsOneWidget);
      expect(reviewMenuEntries(c).single.tooltip, 'Schilder der letzten 7 Tage');
      expect(reviewMenuEntries(c).single.note, isNull, reason: 'nothing is open');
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

  testWidgets('each entry says where it comes from, the street only if known', (tester) async {
    await _run(tester, size: const Size(412, 915), (c) async {
      await c.tripInputs.heardFrom('Kinder', () => c.game.add([SignKind.children], const LatLng(50.002, 10), 0));
      final sign = c.game.insert(SignKind.parking, const LatLng(50.003, 10), 0);
      c.tripInputs.tappedIn(() => c.tripInputs.add(TripKind.sign, sign.at, 0, ref: '${sign.id}'));
      final navigator = Navigator.of(tester.element(find.byType(ReviewGate)));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => ReviewPage(c, street: (at) async => at.latitude > 50.0025 ? 'Testweg' : null),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('Automatisch eingetragen'), findsWidgets);
      expect(find.textContaining('Testweg'), findsNothing);
      await tester.scrollUntilVisible(find.text('Gehört: „Kinder“'), 200, scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(
        find.text('Eingetragen mit Fingertipp'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _settle(tester);
      expect(find.textContaining(RegExp(r'^Testweg · \d+:\d\d Uhr · Richtung\u00A0Norden$')), findsOneWidget);
      // Nothing on this page is spoken.
      expect((c.tripInputs.entries.length, c.game.on), (4, true));
    });
  });

  testWidgets('upright the map stands in the question, across beside the list', (tester) async {
    for (final (size, inside) in const [(Size(412, 915), true), (Size(915, 412), false)]) {
      await _run(tester, size: size, (c) async {
        await _end(tester, c);
        await _tap(tester, 'Prüfen');
        final map = find.byType(ReviewPreview);
        expect(find.ancestor(of: map, matching: find.byType(ReviewQuestion)), inside ? findsOneWidget : findsNothing);
        expect(tester.getSize(map).height, inside ? 180 : 412 - 56);
        if (!inside) expect(tester.getSize(map).width, 915 / 2);
        expect(tester.getSize(find.widgetWithText(FilledButton, 'Stimmt').first).height, greaterThanOrEqualTo(56));
      });
    }
  });

  testWidgets('the map is turned as the car drove, the arrow stands before the sign', (tester) async {
    await _run(tester, size: const Size(412, 915), (c) async {
      final east = c.game.insert(SignKind.children, const LatLng(50.01, 10), 90);
      c.tripInputs.add(TripKind.sign, east.at, 90, ref: '${east.id}');
      c.tripInputs.add(TripKind.unclear, const LatLng(50.02, 10), null, heard: 'Tempo');
      await _end(tester, c);
      await _tap(tester, 'Prüfen');
      Future<void> choose(String name) async {
        await tester.scrollUntilVisible(find.text(name), 200, scrollable: find.byType(Scrollable).first);
        await _tap(tester, name);
        await tester.ensureVisible(find.byType(ReviewPreview));
        await _settle(tester);
      }

      final arrow = find.byKey(const ValueKey('came-from')), sign = find.byKey(const ValueKey('asked-sign'));
      await choose('Kinder');
      final from = tester.getCenter(find.byIcon(Icons.navigation).first), to = tester.getCenter(sign);
      expect(from.dx, closeTo(to.dx, 1), reason: 'it drove east, and that is up');
      expect(from.dy - to.dy, inInclusiveRange(40, 75));
      final map = tester.getRect(find.byType(ReviewPreview));
      expect(map.contains(from + const Offset(0, 22)) && map.contains(to - const Offset(0, 28)), isTrue);
      expect(find.bySemanticsLabel(RegExp('Karte: Hier bist du Richtung\u00A0Osten gefahren.')), findsOneWidget);

      await choose('Unklar gehört');
      expect(arrow, findsNothing);
      expect(find.byIcon(Icons.navigation), findsNothing);
      expect(find.textContaining('Richtung\u00A0unbekannt'), findsWidgets);
    });
  });

  testWidgets('after an answer the page scrolls to the next open question, however far', (tester) async {
    await _run(tester, (c) async {
      for (var i = 0; i < 30; i++) {
        final s = c.game.insert(SignKind.parking, LatLng(50.01 + i / 100, 10), 0);
        c.tripInputs.add(TripKind.sign, s.at, 0, ref: '${s.id}');
      }
      await _end(tester, c);
      await _tap(tester, 'Prüfen');
      await tester.scrollUntilVisible(find.text('Zebrastreifen'), 100, scrollable: find.byType(Scrollable).first);
      // The last question is answered first: the next open one is the first again.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -20000));
      await _settle(tester);
      await tester.tap(find.text('Stimmt').last);
      await _settle(tester);
      expect(find.text('Stopp'), findsOneWidget);
      expect(_active(tester, 'Stopp'), isTrue);
      expect(tester.getRect(find.text('Stopp')).top, inInclusiveRange(0, 667));
    });
  });

  testWidgets('a limit for those who turn off, and deleted roadworks, have their own answers', (tester) async {
    await _run(tester, size: const Size(412, 915), (c) async {
      final works = RoadReport(
        id: 'w',
        kind: ReportKind.roadworks,
        position: _here,
        end: _here,
        madeAt: DateTime(2026),
      );
      c.tripInputs.add(TripKind.asked, _here, 0, sign: 70, heard: CameraTexts.heard);
      c.tripInputs.add(TripKind.gone, _here, 0, ref: 'w', saved: [works.encode()]);
      await _end(tester, c);
      await _tap(tester, 'Prüfen');
      expect(find.text('Alle stimmen (2)'), findsOneWidget, reason: 'not the two that are asked');
      await _tap(tester, 'Alle stimmen (2)');
      expect(_active(tester, 'Galt Tempo 70 für dich?'), isTrue);
      await _answer(tester, 'Galt Tempo 70 für dich?', 'Ja');
      expect(c.limits.savedTrails.map((t) => t.kmh), [70]);
      const gone = 'Baustelle gelöscht. Ist sie wirklich weg?';
      expect(_active(tester, gone), isTrue);
      expect(_button(gone, 'Löschen'), findsNothing);
      await _answer(tester, gone, 'Noch da');
      expect(c.reports.all.single.id, 'w');
      expect(find.text('Später'), findsNothing);
    });
  });

  for (final size in const [Size(412, 915), Size(915, 412)]) {
    testWidgets('the picture of the sign stands beside the map while it is asked, $size', (tester) async {
      final pictures = _Pictures();
      await _run(tester, size: size, pictures: pictures, (c) async {
        c.tripInputs.add(
          TripKind.asked,
          _here,
          0,
          sign: 70,
          heard: CameraTexts.heard,
          picture: (cut: _png, photo: null, box: null, reading: null),
        );
        await _end(tester, c);
        await _tap(tester, 'Prüfen');
        final picture = find.byType(Image), map = find.byType(ReviewPreview);
        final alone = tester.getSize(map).width;
        expect(picture, findsNothing, reason: 'the first two were said');
        await _tap(tester, 'Alle stimmen (2)');
        expect(tester.getSize(picture), ReviewPlace.size);
        expect(find.bySemanticsLabel(CameraTexts.pictureSemantics), findsOneWidget);
        expect(tester.getSize(map).width, closeTo(alone - 128, 1));
        expect(tester.getRect(map).left - tester.getRect(picture).right, 8);
        await _answer(tester, 'Galt Tempo 70 für dich?', 'Nein');
        expect(picture, findsNothing);
        expect(pictures.kept, hasLength(1), reason: 'kept for a week');
      });
    });
  }

  testWidgets('with large text the buttons stand below each other', (tester) async {
    for (final (scale, below) in const [(1.0, false), (1.3, true)]) {
      await _run(tester, size: const Size(360, 640), textScale: scale, (c) async {
        await _end(tester, c);
        await _tap(tester, 'Prüfen');
        final a = tester.getRect(_button('Stopp', 'Stimmt')), b = tester.getRect(_button('Stopp', 'Löschen'));
        expect(b.top > a.bottom, below);
      });
    }
  });

  testWidgets('"Alle stimmen (N)" is not cut off with very large text', (tester) async {
    await _run(tester, size: const Size(360, 640), textScale: 2, (c) async {
      await _end(tester, c);
      await _tap(tester, 'Prüfen');
      final text = tester.renderObject<RenderParagraph>(find.text('Alle stimmen (2)'));
      expect(text.didExceedMaxLines, isFalse);
      expect(text.size.height, lessThanOrEqualTo(tester.getSize(find.byType(FilledButton).first).height));
    });
  });

  for (final size in const [Size(375, 667), Size(760, 360)]) {
    testWidgets('move by finger and choose again at $size with large text', (tester) async {
      await _run(tester, size: size, textScale: 1.3, (c) async {
        await _end(tester, c);
        await _tap(tester, 'Prüfen');
        await _answer(tester, 'Stopp', 'Verschieben');
        await tester.drag(
          find.byKey(const ValueKey('move-handle')),
          const Offset(40, 30),
          touchSlopX: 0,
          touchSlopY: 0,
        );
        await _settle(tester);
        await tester.ensureVisible(find.text('Hier'));
        await _tap(tester, 'Hier');
        expect(distanceMeters(c.game.signs.first.at, _here), greaterThan(5));

        await _answer(tester, 'Stopp', 'Falsch verstanden');
        expect(find.text('Was war es?'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('choice-Kinder')),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.byKey(const ValueKey('choice-Kinder')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('choice-Kinder')));
        await _settle(tester);
        expect(c.game.signs.first.kind, SignKind.children);
        await _answer(tester, 'Zebrastreifen', 'Stimmt');
        await _tap(tester, 'Fertig');
        expect(find.byType(ReviewPage), findsNothing);
        expect(c.tripInputs.entries.every((e) => e.checked), isTrue);
      });
    });
  }

  testWidgets('old roadworks: "Noch da?" with two buttons, confirmed or deleted', (tester) async {
    for (final (button, left) in const [('Noch da', 1), ('Löschen', 0)]) {
      await _run(tester, (c) async {
        c.reports.restore(
          RoadReport(
            id: 'old',
            kind: ReportKind.roadworks,
            position: _here,
            end: const LatLng(50.002, 10),
            madeAt: DateTime.now().subtract(const Duration(days: 36)),
          ),
        );
        await _end(tester, c);
        await _tap(tester, 'Prüfen');
        await _tap(tester, 'Alle stimmen (2)');
        await _settle(tester);
        // The old roadworks are asked about one by one.
        expect(find.text('Länger nicht bestätigt'), findsOneWidget);
        expect(_active(tester, 'Baustelle noch da?'), isTrue);
        expect(find.textContaining('Zuletzt bestätigt vor 5 Wochen'), findsOneWidget);
        expect(find.text('Verschieben'), findsNothing);
        expect(
          tester.getSize(find.ancestor(of: find.text(button), matching: find.bySubtype<ButtonStyleButton>())).width,
          greaterThanOrEqualTo(150),
        );
        await _answer(tester, 'Baustelle noch da?', button);
        expect(c.reports.all, hasLength(left));
        expect(_button('Baustelle noch da?', 'Rückgängig'), left == 1 ? findsNothing : findsOneWidget);
      }, size: const Size(360, 667));
    }
  });
}
