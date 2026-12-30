import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_camera.dart';
import 'package:navi/texts_caution.dart';
import 'package:navi/widgets/camera_align_page.dart';
import 'package:navi/widgets/camera_badges.dart';
import 'package:navi/widgets/camera_picture.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/speed_widgets.dart';

import 'support/drawn_signs.dart';
import 'support/fake_camera.dart';
import 'support/flutter_fonts.dart';
import 'support/harness.dart';
import 'support/sign_looks.dart';

/// Set NAVI_SHOTS to a folder to get pictures of the screens.
final String? _shots = Platform.environment['NAVI_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(
      Offset.zero & tester.view.physicalSize,
    );
    final b = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

Position _at(int s, {double speed = 14}) => Position(
  latitude: 50 + s * 0.00012,
  longitude: 10,
  timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: s)),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: 0,
);

void main() {
  late FakeCamera camera;
  late List<SignLook> road;

  setUpAll(() async {
    Future<void> load(String family, List<String> files) async {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(Future.value(ByteData.view(File('$flutterFonts/$f').readAsBytesSync().buffer)));
      }
      await loader.load();
    }

    await load('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
    if (_shots != null) await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
  });

  setUp(() {
    // Real time runs while a picture is made: then the map looks for its cache.
    final cache = Directory.systemTemp.createTempSync('navi-test');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(paths, (_) async => cache.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      cache.deleteSync(recursive: true);
    });
    camera = FakeCamera();
    road = [];
    final before = CameraWatch.instance;
    CameraWatch.instance = CameraWatch(
      camera,
      read: (_, _) async => road,
      now: () => TestWidgetsFlutterBinding.instance.clock.now(),
    );
    addTearDown(() => CameraWatch.instance = before);
  });

  Map<String, Object> prefs({bool on = true, Appearance look = Appearance.light}) => {
    'note_settings': '{"ask":false,"send":false}',
    'map_view': MapViewSettings(cameraTest: on, appearance: look).encode(),
    'mic_on': false,
  };

  for (final (size, scale, look) in [
    (const Size(360, 640), 1.0, Appearance.light),
    (const Size(412, 915), 1.0, Appearance.light),
    (const Size(412, 915), 2.0, Appearance.dark),
    (const Size(915, 412), 1.0, Appearance.light),
    (const Size(760, 360), 2.0, Appearance.dark),
  ]) {
    testWidgets('what the camera puts in on a drive $size x$scale ${look.name}: banner, button, tick', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final handle = tester.ensureSemantics();
      final name = '${size.width.toInt()}x${size.height.toInt()}-$scale-${look.name}';
      await runNavi(tester, size, FakeServers(), prefs: prefs(look: look), (gps, settle) async {
        var s = 0;
        Future<void> pass(SignLook what) async {
          for (final shown in [true, true, false, false, false]) {
            road = [if (shown) what];
            gps.positions.add(_at(s++));
            await settle();
          }
        }

        final banner = find.byKey(const ValueKey('camera-banner'));
        for (; s < 9;) {
          gps.positions.add(_at(s++));
          await settle();
        }
        await pass(sign(120));
        expect(tester.takeException(), isNull);
        expect(find.text('Kamera: Tempo 120'), findsOneWidget);
        final box = tester.getRect(banner), weg = tester.getRect(find.widgetWithText(TextButton, CameraTexts.reject));
        expect((Offset.zero & size).contains(box.topLeft) && (Offset.zero & size).contains(box.bottomRight), isTrue);
        expect(weg.height, greaterThanOrEqualTo(56));
        expect(find.bySemanticsLabel(CameraTexts.rejectSemantics), findsOneWidget);
        expect(tester.getRect(find.byKey(const ValueKey('map-menu-toggle'))).overlaps(box), isFalse);
        await _shot(tester, 'kamera-banner-$name');
        await tester.tap(find.text(CameraTexts.reject));
        await settle();
        expect(banner, findsNothing);
        expect(find.byWidgetPredicate((w) => w is SpeedLimitSign && w.kmh == 120), findsNothing);

        for (var i = 0; i < 6; i++) {
          gps.positions.add(_at(s++));
          await settle();
        }
        await pass(shape(SeenSign.noOvertakingTrucksEnd));
        expect(find.textContaining('Kamera: Ende'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _shot(tester, 'kamera-schild-$name');
        expect(find.byType(SeenCard), findsNothing);
        CameraWatch.instance.use(false);
      });
      handle.dispose();
    });
  }

  testWidgets('what holds already: the camera sign turns green for two seconds', (tester) async {
    final handle = tester.ensureSemantics();
    final watch = CameraWatch.instance;
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: prefs(), (gps, settle) async {
      var s = 0;
      Future<void> go(int n) async {
        for (var i = 0; i < n; i++) {
          gps.positions.add(_at(s++));
          await settle();
        }
      }

      await go(9);
      for (var round = 0; round < 2; round++) {
        road = [sign(50)];
        await go(2);
        road = [];
        for (var i = 0; i < 6 && watch.agrees == null; i++) {
          await go(1);
        }
        if (round == 0) await go(6);
      }
      expect(find.bySemanticsLabel(CameraTexts.agrees('50')), findsOneWidget);
      await _shot(tester, 'kamera-haken');
      watch.use(false);
    });
    handle.dispose();
  });

  testWidgets('without the permission the reason stands in red, a tap takes it away', (tester) async {
    camera.answer = CameraStart.denied;
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: prefs(), (gps, settle) async {
      for (var s = 0; s < 14; s++) {
        gps.positions.add(_at(s));
        await settle();
      }
      expect(find.byKey(const ValueKey('camera-indicator')), findsNothing);
      await _shot(tester, 'kamera-verweigert');
      await tester.tap(find.text(CameraTexts.denied));
      await settle();
      expect(find.text(CameraTexts.denied), findsNothing);
      CameraWatch.instance.use(false);
    });
  });

  testWidgets('every switch of the sheet tells a screen reader its state and can be tapped', (tester) async {
    final handle = tester.ensureSemantics();
    final seen = <MapViewSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: seen.add),
        ),
      ),
    );
    for (final (title, label, on) in [
      (Texts.fineSwitchTitle, Texts.fineSwitchSemantics, true),
      (CautionTexts.switchTitle, CautionTexts.switchSemantics, true),
      (CameraTexts.title, CameraTexts.semantics, false),
    ]) {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.widgetWithText(SwitchListTile, title)),
        isSemantics(label: label, hasToggledState: true, isToggled: on, hasTapAction: true),
        reason: title,
      );
    }
    await tester.tap(find.text(CameraTexts.title));
    await tester.pump();
    expect(seen.last.cameraTest, isTrue);
    handle.dispose();
    CameraWatch.instance.use(false);
  });

  testWidgets('no camera on this phone: no switch', (tester) async {
    camera.available = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: (_) {}),
        ),
      ),
    );
    expect(find.text(CameraTexts.title), findsNothing);
  });

  testWidgets('switch, align standing, and the picture goes as soon as the car rolls', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: prefs(on: false), (gps, settle) async {
      gps.positions.add(_at(0, speed: 0));
      await settle();
      await tester.tap(find.byIcon(Icons.tune).first);
      await settle();
      expect(find.text(CameraTexts.align), findsNothing);
      await tester.ensureVisible(find.text(CameraTexts.title));
      await settle();
      await tester.tap(find.text(CameraTexts.title));
      await settle();
      expect(camera.starts, 1, reason: 'the phone asks now, not on the road');
      expect(camera.running, isFalse);
      await tester.ensureVisible(find.text(CameraTexts.align));
      await settle();
      await _shot(tester, 'kamera-blatt');
      await tester.tap(find.text(CameraTexts.align));
      await settle();
      expect(camera.running, isTrue);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await settle();
      expect(find.byType(RawImage), findsWidgets);
      expect(find.text(CameraTexts.waiting), findsNothing);
      await _shot(tester, 'kamera-ausrichten');
      // The phone keeps a picture of the screen when the app is left.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await settle();
      expect(find.text(CameraTexts.waiting), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      gps.positions.add(_at(1, speed: 5));
      await settle();
      expect(find.byType(CameraAlignPage), findsNothing);
      await settle();
      expect(find.text(CameraTexts.onlyStanding), findsOneWidget);
      await _shot(tester, 'kamera-blatt-fahrt');
      CameraWatch.instance.use(false);
    });
  });

  for (final (size, scale, look, rotation) in [
    (const Size(360, 640), 1.0, Appearance.light, 90),
    (const Size(412, 915), 2.0, Appearance.dark, 90),
    (const Size(915, 412), 1.0, Appearance.light, 0),
    (const Size(760, 360), 2.0, Appearance.dark, 180),
  ]) {
    testWidgets('aligning $size x$scale ${look.name}: colour, a frame around the sign, a tap makes it sharp', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(loadPlates);
      final wide = size.width > size.height;
      // As the sensor gives it: turned, if the phone stands upright.
      camera.show = picture(
        [Placed(limitSign('30'), wide ? 280 : 200, 70, 34)],
        width: wide ? 360 : 240,
        height: wide ? 162 : 192,
        background: (x, y) => y < 80 ? sky : ((x - 120).abs() < (y - 80) * 1.2 ? (95, 95, 100) : (70, 120, 60)),
        rotation: rotation,
      );
      road = lookAtSigns(camera.show!, all: false);
      expect(road.first.what.kmh, 30);
      final handle = tester.ensureSemantics();
      await runNavi(tester, size, FakeServers(), prefs: prefs(look: look), (gps, settle) async {
        gps.positions.add(_at(0, speed: 0));
        await settle();
        CameraAlignPage.open(tester.element(find.byType(Scaffold).first));
        Future<void> wait() async {
          await settle();
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await settle();
        }

        await wait();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        await wait();
        await wait();
        expect(tester.takeException(), isNull);
        final shown = tester.getRect(find.byType(CameraPicture));
        final painter = tester
            .widgetList<CustomPaint>(
              find.descendant(of: find.byType(CameraPicture), matching: find.byType(CustomPaint)),
            )
            .map((p) => p.foregroundPainter)
            .whereType<CameraMarksPainter>()
            .single;
        expect(painter.marks, hasLength(1));
        expect(find.text(CameraTexts.saw('Tempo 30')), findsOneWidget);
        expect(find.text(CameraTexts.focusFree), findsOneWidget);
        // Upright on the screen the sign is on the right, in the upper part.
        final box = tester.renderObject<RenderBox>(find.byType(RawImage));
        final middle = box.localToGlobal(
          Offset(
            painter.marks.single.at.center.dx * box.size.width,
            painter.marks.single.at.center.dy * box.size.height,
          ),
        );
        expect(middle.dx, greaterThan(shown.center.dx));
        expect(middle.dy, lessThan(shown.center.dy));
        final name = 'ausrichten-${size.width.toInt()}x${size.height.toInt()}-$scale-${look.name}';
        await _shot(tester, '$name-automatisch');

        final before = tester.getRect(find.byType(CameraPicture));
        await tester.tapAt(middle.translate(-60, 30));
        await tester.pump();
        await _shot(tester, '$name-tippen');
        expect(tester.takeException(), isNull);
        camera.taps.clear();
        await tester.tapAt(middle);
        await tester.pump();
        expect(camera.taps.single.$1, closeTo(painter.marks.single.at.center.dx, .01));
        expect(camera.taps.single.$2, closeTo(painter.marks.single.at.center.dy, .01));
        await settle();
        expect(find.text(CameraTexts.sharp), findsOneWidget);
        expect(tester.getRect(find.byType(CameraPicture)), before, reason: 'the picture does not jump');
        await _shot(tester, '$name-gewaehlt');
        camera.distance = null;
        tester.semantics.tap(find.semantics.byLabel(CameraTexts.previewSemantics));
        await settle();
        expect(camera.taps.last, (.5, .5));
        expect(find.text(CameraTexts.notSharp), findsOneWidget);
        camera.distance = .2;
        await tester.tapAt(middle);
        await settle();
        await tester.ensureVisible(find.text(CameraTexts.focusBySelf));
        await settle();
        await tester.tap(find.text(CameraTexts.focusBySelf));
        await settle();
        expect(find.text(CameraTexts.focusFree), findsOneWidget);
        expect(camera.bySelf, 1);
        expect(tester.takeException(), isNull);
        CameraWatch.instance.use(false);
      });
      handle.dispose();
    });
  }

  test('the choice is saved', () {
    expect(jsonDecode(const MapViewSettings(cameraTest: true).encode()), containsPair('cameraTest', true));
  });
}
