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
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_camera.dart';
import 'package:navi/texts_caution.dart';
import 'package:navi/widgets/camera_align_page.dart';
import 'package:navi/widgets/camera_badges.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/osm_attribution.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/speedometer.dart';

import 'support/fake_camera.dart';
import 'support/flutter_fonts.dart';
import 'support/harness.dart';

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
  late List<SeenLimit> road;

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
    CameraWatch.instance = CameraWatch(camera, read: (_) async => road);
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
    testWidgets('the card on a drive $size x$scale ${look.name}: free of everything else, no sign', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final handle = tester.ensureSemantics();
      await runNavi(tester, size, FakeServers(), prefs: prefs(look: look), (gps, settle) async {
        for (var s = 0; s < 14; s++) {
          if (s == 12) road = [(kmh: 120, score: 0.8, diameter: 60)];
          gps.positions.add(_at(s));
          await settle();
        }
        expect(tester.takeException(), isNull);
        final card = tester.getRect(find.byKey(const ValueKey('camera-card')));
        expect(find.text('Kamera sah: 120'), findsOneWidget);
        expect(find.bySemanticsLabel(CameraTexts.sawSemantics(120)), findsOneWidget);
        expect(find.byKey(const ValueKey('camera-indicator')), findsOneWidget);
        expect((Offset.zero & size).contains(card.topLeft) && (Offset.zero & size).contains(card.bottomRight), isTrue);
        for (final other in [
          find.byType(Speedometer),
          find.descendant(of: find.byType(OsmAttribution), matching: find.byType(Container)), // what is seen of it
          find.byIcon(Icons.close),
          find.byType(MapLimitSign),
          find.byKey(const ValueKey('map-menu-toggle')),
        ]) {
          for (final e in other.evaluate()) {
            expect(tester.getRect(find.byWidget(e.widget)).overlaps(card), isFalse, reason: '$other');
          }
        }
        await _shot(tester, 'kamera-karte-${size.width.toInt()}x${size.height.toInt()}-$scale-${look.name}');
        road = [];
        for (var i = 0; i < 5; i++) {
          await settle();
        }
        expect(find.byType(SeenCard), findsNothing);
        CameraWatch.instance.use(false);
      });
      handle.dispose();
    });
  }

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

  test('the choice is saved', () {
    expect(jsonDecode(const MapViewSettings(cameraTest: true).encode()), containsPair('cameraTest', true));
  });
}
