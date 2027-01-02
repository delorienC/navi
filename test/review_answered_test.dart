import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/sign_reading.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/logic/trip_review.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_camera.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/review_gate.dart';
import 'package:navi/widgets/review_menu_entry.dart';
import 'package:navi/widgets/review_page.dart';
import 'package:navi/widgets/review_photo_page.dart';
import 'package:navi/widgets/review_place.dart';
import 'package:navi/widgets/review_preview.dart';
import 'package:navi/widgets/review_question.dart';
import 'package:navi/widgets/training_switch.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

/// The answered signs of the last days, the whole photo, the way driven and "Ergänzen".
const _here = LatLng(50, 10);

class _Pictures extends SignPictures {
  final kept = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String name) async => kept[name];
  @override
  Future<void> delete(String name) async => kept.remove(name);
  @override
  Future<void> keepOnly(Set<String> names) async {}
}

Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, width + .0, height + .0), Paint()..color = Colors.teal);
  final image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

TripEntry _asked(int id, {bool checked = false, Duration ago = Duration.zero, bool unread = false}) => TripEntry(
  id: id,
  kind: TripKind.asked,
  at: _here,
  bearing: 0,
  when: DateTime.now().subtract(ago),
  sign: 70,
  heard: CameraTexts.heard,
  checked: checked,
  picture: 'cut',
  photo: 'photo',
  box: (x: .75, y: .5, r: .05),
  reading: SignReading(const (kmh: 70, sign: null), unread: unread),
  way: [for (var m = -90; m <= 30; m += 10) LatLng(50 + m / 111195, 10 + (m < -40 ? (m + 40) / 90000 : 0))],
);

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> run(
    WidgetTester tester,
    List<TripEntry> entries,
    Future<void> Function(NaviController c) body, {
    Size size = const Size(412, 915),
    bool open = true,
    double textScale = 1,
  }) async {
    SharedPreferences.setMockInitialValues({
      'trip_inputs': [for (final e in entries) e.encode()],
    });
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pictures = _Pictures();
    await tester.runAsync(() async {
      pictures.kept['cut'] = await _png(192, 288);
      pictures.kept['photo'] = await _png(1500, 1000);
    });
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
          home: Scaffold(body: Stack(children: [ReviewGate(c)])),
        ),
      );
      await settle(tester);
      if (open) c.tripInputs.want(true);
      await settle(tester);
      await body(c);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      await tester.pump(const Duration(minutes: 11));
    }, () => MockClient((_) async => http.Response('', 404)));
  }

  /// Decodes the pictures, which takes real time.
  Future<void> show(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await settle(tester);
  }

  Finder question(int id) => find.byWidgetPredicate((w) => w is ReviewQuestion && w.item.id == id, skipOffstage: false);

  testWidgets('answered ones stand below the open ones, the newest first, and open with a tap', (tester) async {
    await run(
      tester,
      [
        _asked(0, checked: true, ago: const Duration(days: 5)),
        _asked(1, checked: true, ago: const Duration(days: 2)),
        _asked(2),
      ],
      (c) async {
        expect(TripReview(c).open, 1);
        expect(reviewMenuEntries(c).single.note, '1 noch ungeprüft');
        final header = tester.getTopLeft(find.text('Beantwortet, letzte 7 Tage')).dy;
        expect(find.text('Nach 7 Tagen löscht Navi die Fotos.'), findsOneWidget);
        expect(tester.getSemantics(find.text('Beantwortet, letzte 7 Tage')).label, 'Beantwortet, letzte 7 Tage');
        double top(int id) => tester.getTopLeft(question(id)).dy;
        expect([top(2) < header, header < top(1), top(1) < top(0)], everyElement(isTrue));
        Finder inside(String text) => find.descendant(of: question(1), matching: find.text(text));
        expect(inside('Nicht eingetragen: Tempo 70'), findsOneWidget);
        expect(inside('Geprüft'), findsOneWidget);
        expect(find.descendant(of: question(1), matching: find.byType(ButtonStyleButton)), findsNothing);
        await tester.tap(question(1));
        await settle(tester);
        expect(find.descendant(of: question(1), matching: find.byType(ReviewPreview)), findsOneWidget);
        // The answer can still be changed.
        await tester.ensureVisible(inside('Ja'));
        await settle(tester);
        await tester.tap(inside('Ja'));
        await settle(tester);
        expect(c.limits.savedTrails.map((t) => t.kmh), [70]);
        expect(c.tripInputs.entries.firstWhere((e) => e.id == 1).kind, TripKind.limit);
      },
    );
  });

  testWidgets('with nothing open the page is still there, and deleting takes the photo at once', (tester) async {
    await run(tester, [_asked(0, checked: true)], (c) async {
      expect(find.byType(ReviewPage), findsOneWidget);
      expect(find.text('Alle Fragen beantwortet'), findsOneWidget);
      expect(reviewMenuEntries(c).single.tooltip, 'Schilder der letzten 7 Tage');
      await tester.tap(question(0));
      await settle(tester);
      await tester.tap(find.text('Ja')); // now a limit, which can be deleted
      await settle(tester);
      await tester.tap(question(0));
      await settle(tester);
      await tester.tap(find.text('Löschen'));
      await settle(tester);
      expect((c.tripInputs.pictures as _Pictures).kept, isEmpty);
      await tester.tap(find.text('Fertig'));
      await settle(tester);
      expect(reviewMenuEntries(c), isEmpty);
    });
  });

  testWidgets('the whole photo: small beside the map, large with a tap, gone when the car drives off', (tester) async {
    await run(tester, [_asked(0)], (c) async {
      await show(tester);
      final small = find.byKey(const ValueKey('open-photo')), place = tester.getRect(find.byType(ReviewPlace));
      expect(tester.getSize(small), ReviewPlace.size);
      expect(tester.getRect(small).left, place.left);
      expect(find.byIcon(Icons.zoom_in), findsOneWidget);
      // A screen reader takes only the picture for the picture, not the whole entry.
      expect(tester.getSemantics(small).rect.size, ReviewPlace.size);
      expect(tester.getSemantics(small).label, CameraTexts.pictureOpens);
      await tester.tap(small);
      await settle(tester);
      await show(tester);
      expect(find.byType(ReviewPhotoPage), findsOneWidget);
      expect(find.text('Die Fahrbahn ist absichtlich unscharf.'), findsOneWidget);
      expect(find.text('Tempo 70'), findsOneWidget);
      expect(tester.getSize(find.byTooltip('Schließen')).shortestSide, greaterThanOrEqualTo(56));
      // The frame has the size of the photo, so that it lies around the sign.
      final frame = tester.getSize(find.byKey(const ValueKey('sign-frame')));
      expect(frame.width / frame.height, closeTo(1.5, .01));
      // As wide as the phone: it was as narrow as "Schließen", also when pulled apart.
      expect(frame.width, 412);
      expect(tester.getSize(find.byType(InteractiveViewer)).width, 412);
      // Lying, "Schließen" takes no height from the photo.
      tester.view.physicalSize = const Size(915, 412) * tester.view.devicePixelRatio;
      await settle(tester);
      expect(tester.getSize(find.byType(InteractiveViewer)).height, greaterThan(300));
      expect(tester.getSize(find.byType(InteractiveViewer)).width, 915);
      tester.view.physicalSize = const Size(412, 915) * tester.view.devicePixelRatio;
      await settle(tester);
      await tester.tap(find.byTooltip('Schließen'));
      await settle(tester);
      expect(find.byType(ReviewPage), findsOneWidget);

      await tester.tap(small);
      await settle(tester);
      c.applyPosition(_here, speed: 10);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.byType(ReviewPhotoPage), findsNothing);
      expect(find.byType(ReviewPage), findsNothing);
    });
  });

  testWidgets('the blue line with arrowheads shows the way, also while the sign is moved', (tester) async {
    final old = TripEntry(id: 1, kind: TripKind.unclear, at: _here, bearing: 0, when: DateTime.now(), heard: 'x');
    await run(tester, [_asked(0), old], (c) async {
      final line = find.byKey(const ValueKey('driven-way')), tip = find.byKey(const ValueKey('way-tip'));
      expect(line, findsOneWidget);
      expect(tip, findsOneWidget);
      expect(find.byKey(const ValueKey('way-arrow')), findsWidgets);
      expect(find.byKey(const ValueKey('came-from')), findsNothing);
      expect(
        tester.getCenter(tip).dy,
        lessThan(tester.getCenter(find.byKey(const ValueKey('asked-sign'))).dy),
        reason: 'up is where it drove',
      );
      expect(find.text('Blaue Linie: so bist du gefahren. Die Pfeilspitzen zeigen die Richtung.'), findsOneWidget);
      await tester.tap(find.text('Ja'));
      await settle(tester);
      // Before the way was kept: only the arrow for the direction, no line and no words about it.
      expect(line, findsNothing);
      expect(tip, findsNothing);
      expect(find.textContaining('Blaue Linie'), findsNothing);
      expect(find.byKey(const ValueKey('came-from')), findsOneWidget);

      await tester.ensureVisible(question(0));
      await tester.tap(question(0));
      await settle(tester);
      await tester.ensureVisible(find.text('Verschieben'));
      await tester.tap(find.text('Verschieben'));
      await settle(tester);
      expect(find.byKey(const ValueKey('move-handle')), findsOneWidget);
      expect(line, findsOneWidget);
    });
  });

  for (final (size, scale) in const [(Size(412, 915), 1.0), (Size(360, 640), 2.0), (Size(915, 412), 1.0)]) {
    testWidgets('"Ergänzen" at $size, letters x$scale: several at once, then a line at the entry', (tester) async {
      await run(tester, size: size, textScale: scale, [_asked(0, unread: true)], (c) async {
        expect(find.text('Zusatz nicht gelesen'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Unter dem Schild steht ein Zusatz')), findsOneWidget);
        expect(find.text('Ergänzen'), findsNothing, reason: 'first whether it counts at all');
        Future<void> tap(Finder what) async {
          await tester.ensureVisible(what);
          await settle(tester);
          await tester.tap(what);
          await settle(tester);
        }

        await tap(find.text('Ja'));
        expect(find.text('Zusatz nicht gelesen'), findsNothing);
        await tap(question(0));
        await tap(find.text('Ergänzen'));
        expect(find.text('Was stand noch darunter?'), findsOneWidget);
        await tap(find.text('2 km'));
        await tap(find.text('200 m').last);
        await tap(find.text('bis'));
        await tap(find.text('6 Uhr').last);
        await tap(find.text('Schild wählen'));
        final stop = find.byKey(const ValueKey('choice-Stopp'));
        await tester.scrollUntilVisible(stop, 100, scrollable: find.byType(Scrollable).last);
        await tap(stop);
        await tap(find.text('Übernehmen'));
        const line = 'Zweites Schild: Stopp · Gilt für 2 km · Beginnt in 200 m · 22–6 Uhr';
        expect(find.text(line, skipOffstage: false), findsOneWidget);
        expect(c.game.signs.single.kind, SignKind.stop);
        final trail = c.limits.savedTrails.single;
        expect((trail.length, trail.window), (2000, const TimeWindow(22 * 60, 6 * 60)));
        expect(trail.path, hasLength(2), reason: 'it begins behind the short stretch that was saved');
        expect(TripReview(c).open, 0);
        expect(find.text('Beantwortet, letzte 7 Tage'), findsNothing, reason: 'the second sign is a new one');

        // Once more: it begins with what was added; "Abbrechen" changes nothing.
        await tap(question(0));
        await tap(find.text('Ergänzen').first);
        expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '2 km')).selected, isTrue);
        await tap(find.text('Nur Lkw'));
        await tap(find.text('Abbrechen'));
        expect(c.limits.savedTrails, hasLength(1));
      });
    });
  }

  testWidgets('the sheet of the map view leads there, not while driving', (tester) async {
    await run(tester, [_asked(0, checked: true)], open: false, (c) async {
      Future<void> sheet() async {
        showMapViewSheet(
          tester.element(find.byType(ReviewGate)),
          settings: const MapViewSettings(),
          onChanged: (_) {},
          c: c,
        ).ignore();
        await settle(tester);
        await tester.ensureVisible(find.byType(ReviewSheetButton));
        await settle(tester);
      }

      final button = find.widgetWithText(OutlinedButton, 'Schilder der letzten 7 Tage');
      await sheet();
      expect(tester.getSize(button).height, greaterThanOrEqualTo(56));
      c.applyPosition(_here, speed: 10);
      await settle(tester);
      expect(tester.widget<OutlinedButton>(button).enabled, isFalse);
      expect(find.text('Prüfen geht nur im Stand.'), findsOneWidget);
      c.applyPosition(_here);
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(find.byType(ReviewPage), findsOneWidget);
    });
  });

  testWidgets('the switch for training photos: only where other apps cannot read them, off at first', (tester) async {
    const device = MethodChannel('navi/device');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(device, null));
    expect(const MapViewSettings().training, isFalse);
    expect(MapViewSettings.decode(const MapViewSettings(training: true).encode()).training, isTrue);
    for (final sdk in [29, 30]) {
      messenger.setMockMethodCallHandler(device, (_) async => sdk);
      bool? got;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TrainingSwitch(key: ValueKey(sdk), on: false, onChanged: (v) => got = v, note: Text.new),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fotos für das Training bereitstellen'), sdk < 30 ? findsNothing : findsOneWidget);
      if (sdk < 30) continue;
      expect(find.textContaining('Menschen und Kennzeichen'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      expect(got, isTrue);
    }
  });
}
