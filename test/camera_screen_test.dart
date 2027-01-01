import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/camera_sight.dart';
import 'package:navi/logic/camera_tuning.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/sign_arch.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_camera.dart';
import 'package:navi/texts_caution.dart';
import 'package:navi/widgets/camera_align_page.dart';
import 'package:navi/widgets/camera_badges.dart';
import 'package:navi/widgets/camera_picture.dart';
import 'package:navi/widgets/free_drive_overlay.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/mic_banner.dart';
import 'package:navi/widgets/mic_status.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/drawn_signs.dart';
import 'support/fake_camera.dart';
import 'support/fake_speech.dart';
import 'support/fakes.dart';
import 'support/flutter_fonts.dart';
import 'support/harness.dart';
import 'support/sign_looks.dart';

/// A camera in the state the test chooses.
class _Stated extends CameraWatch {
  _Stated(super.camera);
  CameraState shown = CameraState.runs;
  PoorSight? sight;
  Seen? again;
  bool stands = true;

  void change(VoidCallback how) {
    how();
    notifyListeners();
  }

  @override
  bool get running => true;
  @override
  CameraState get state => shown;
  @override
  PoorSight? get poor => sight;
  @override
  Seen? get agrees => again;
  @override
  bool get standing => stands;
}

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
    camera = FakeCamera()..road = () => road;
    road = [];
    final before = CameraWatch.instance;
    CameraWatch.instance = CameraWatch(camera, now: () => TestWidgetsFlutterBinding.instance.clock.now());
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
      expect(find.bySemanticsLabel(CameraTexts.signSemantics(CameraTexts.agrees('50'))), findsOneWidget);
      await _shot(tester, 'kamera-haken');
      watch.use(false);
    });
    handle.dispose();
  });

  for (final (size, scale, look) in [
    (const Size(360, 640), 1.0, Appearance.light),
    (const Size(412, 915), 2.0, Appearance.dark),
    (const Size(915, 412), 1.0, Appearance.light),
  ]) {
    testWidgets('a sign that is known is only told of $size x$scale: dark, without a button', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final all = {
        ...prefs(look: look),
        'map_view': MapViewSettings(cameraTest: true, allSigns: true, appearance: look).encode(),
      };
      await runNavi(tester, size, FakeServers(), prefs: all, (gps, settle) async {
        for (var s = 0; s < 14; s++) {
          gps.positions.add(_at(s));
          await settle();
        }
        final mic = tester.widget<FreeDriveOverlay>(find.byType(FreeDriveOverlay)).controller.mic;
        mic.tellRead(CameraTexts.known('Tempo 50'), (kmh: 50, sign: null), known: true);
        await settle();
        expect(find.text('Schon bekannt: Tempo 50'), findsOneWidget);
        expect(find.byIcon(Icons.check), findsNothing);
        expect(find.byKey(const ValueKey('camera-banner')), findsNothing);
        expect(tester.takeException(), isNull);
        await _shot(tester, 'bekannt-${size.width.toInt()}x${size.height.toInt()}-$scale-${look.name}');
        CameraWatch.instance.use(false);
      });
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
      gps.positions.add(_at(1, speed: 0));
      await settle();
      expect(find.text(CameraTexts.onlyStanding), findsNothing, reason: 'the car stands again');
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
      camera.turned = rotation;
      // As the sensor gives it: turned, if the phone stands upright.
      camera.show = picture(
        [Placed(limitSign('30'), wide ? 280 : 200, 70, 34)],
        width: wide ? 360 : 240,
        height: wide ? 162 : 192,
        background: (x, y) => y < 80 ? sky : ((x - 120).abs() < (y - 80) * 1.2 ? (95, 95, 100) : (70, 120, 60)),
        rotation: rotation,
      );
      // Where that is in the picture of the sensor, which is what the reader answers with.
      final f = camera.show!;
      final (x, y) = (wide ? 280.0 : 200.0, 70.0);
      final (sx, sy) = switch (rotation) {
        90 => (y, f.height - x),
        180 => (f.width - x, f.height - y),
        _ => (x, y),
      };
      // The fake camera says it read a picture of 320 x 180.
      final (kx, ky) = (320 / f.width, 180 / f.height);
      road = [
        (
          ring: SignSpot(sx * kx, sy * ky, 17 * kx),
          what: (kmh: 30, sign: null),
          sure: .97,
          chance: .99,
          wide: 1,
          plate: null,
          plateSure: 0,
        ),
      ];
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
        final arch = tester
            .widgetList<CustomPaint>(
              find.descendant(of: find.byType(CameraPicture), matching: find.byType(CustomPaint)),
            )
            .map((p) => p.painter)
            .whereType<SignArchPainter>()
            .single;
        // Shares of the picture as it stands, not as the sensor gave it.
        final (w, h) = (wide ? 360.0 : 240.0, wide ? 162.0 : 192.0);
        expect(arch.arch, SignArch.of(w, h), reason: 'the road ends in the middle at first');
        expect(find.textContaining('Tippen stellt scharf'), findsOneWidget);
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
        Offset road() => tester
            .widgetList<CustomPaint>(
              find.descendant(of: find.byType(CameraPicture), matching: find.byType(CustomPaint)),
            )
            .map((p) => p.painter)
            .whereType<RoadHandlePainter>()
            .single
            .road;
        final middleRoad = road();
        expect(middleRoad, SignArch.of(w, h).road, reason: 'a tap on a sign leaves the arch where it is');

        // Pulled at the handle, from a little beside it: it does not jump to the finger.
        final at = shown.topLeft + Offset(middleRoad.dx * shown.width, middleRoad.dy * shown.height);
        camera.taps.clear();
        final finger = await tester.startGesture(at.translate(30, 6));
        await finger.moveBy(const Offset(4, 0));
        await finger.moveBy(const Offset(26, 0));
        await tester.pump();
        expect(road().dx, closeTo(middleRoad.dx + 30 / shown.width, .01));
        expect(find.text(CameraTexts.saw('Tempo 30')), findsNothing);
        await _shot(tester, '$name-ziehen');
        await finger.moveBy(Offset(shown.width, 0));
        await tester.pump();
        final most = road();
        expect(most.dx, lessThan(.9), reason: 'it stays where signs still fit beside it');
        await finger.up();
        await settle();
        expect(camera.taps, isEmpty, reason: 'what is sharp stays');
        await tester.tapAt(at.translate(-60, -30));
        await settle();
        expect(road(), most);
        final hint = tester.widget<IndexedStack>(find.byType(IndexedStack).first);
        expect((hint.children[hint.index!] as Text).data, CameraTexts.offRight, reason: 'also after a tap');
        await _shot(tester, '$name-gewaehlt');

        // Gone in the middle of it: what was pulled is kept, and the page is as before.
        final again = await tester.startGesture(shown.topLeft + Offset(most.dx * shown.width, most.dy * shown.height));
        await again.moveBy(const Offset(-4, 0));
        await again.moveBy(const Offset(-20, 0));
        await tester.pump();
        expect(tester.widget<CameraPicture>(find.byType(CameraPicture)).pulling, isTrue);
        tester.view.physicalSize = size.flipped;
        await settle();
        tester.takeException(); // the other way round is another test
        expect(tester.widget<CameraPicture>(find.byType(CameraPicture)).pulling, isFalse);
        expect(
          (await SharedPreferences.getInstance()).getStringList('camera_ends_held')!.single,
          startsWith('$rotation '),
        );
        await again.up();
        tester.view.physicalSize = size;
        await settle();
        CameraWatch.instance.aimAt(most);

        // Anywhere else a finger pulls nothing.
        await tester.dragFrom(shown.topLeft.translate(20, 20), const Offset(60, 0));
        await settle();
        expect(road(), most);
        tester.semantics.customAction(
          find.semantics.byLabel(CameraTexts.previewSemantics),
          const CustomSemanticsAction(label: CameraTexts.moveLeft),
        );
        await settle();
        expect(road().dx, closeTo(most.dx - .05, .001));
        camera.distance = null;
        tester.semantics.tap(find.semantics.byLabel(CameraTexts.previewSemantics));
        await settle();
        final end = SignArch.lying(road(), rotation ~/ 90), last = camera.taps.last;
        expect((Offset(last.$1, last.$2) - end).distance, lessThan(.001), reason: 'where the handle is');
        expect(find.text(CameraTexts.notSharp), findsOneWidget);
        camera.distance = .2;
        await tester.tapAt(middle);
        await settle();
        await tester.ensureVisible(find.text(CameraTexts.aimBySelf));
        await settle();
        await tester.tap(find.text(CameraTexts.aimBySelf));
        await settle();
        expect(find.text(CameraTexts.focusFree), findsOneWidget);
        expect(camera.tuned.last.focus, CameraTuning.far);
        expect((road() - middleRoad).distance, lessThan(1e-9));
        expect(tester.takeException(), isNull);
        CameraWatch.instance.use(false);
      });
      handle.dispose();
    });
  }

  Widget corner(Widget child, {double scale = 1, Brightness look = Brightness.light}) => MaterialApp(
    theme: ThemeData(brightness: look),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Align(alignment: Alignment.topRight, child: child),
      ),
    ),
  );

  testWidgets('the sign of the camera shows each state and reads it out', (tester) async {
    final handle = tester.ensureSemantics();
    final watch = _Stated(camera);
    CameraWatch.instance = watch;
    await tester.pumpWidget(corner(const DriveBadges()));
    expect(tester.getSize(find.byType(CameraSign)), const Size(CameraSign.target + 8, CameraSign.target));
    final badge = find.byKey(const ValueKey('camera-indicator'));
    expect(tester.getSize(badge), const Size.square(MicStatus.size));
    for (final (state, words, icon) in [
      (CameraState.runs, CameraTexts.runs, Icons.photo_camera),
      (CameraState.reading, CameraTexts.checking, Icons.hourglass_top),
      (CameraState.unread, CameraTexts.unread, null),
      (CameraState.poor, CameraTexts.poor, Icons.visibility_off),
      (CameraState.agrees, CameraTexts.agrees('50'), Icons.check),
    ]) {
      watch.change(() {
        watch.shown = state;
        watch.again = state == CameraState.agrees ? (kmh: 50, sign: null) : null;
      });
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(CameraTexts.signSemantics(words)), findsOneWidget, reason: state.name);
      expect(icon == null ? find.text('?') : find.byIcon(icon), findsOneWidget, reason: state.name);
      final look = tester.widget<AnimatedContainer>(badge).decoration! as BoxDecoration;
      expect(look.color, switch (state) {
        CameraState.agrees => navGreen,
        CameraState.unread => warnAmber,
        _ => stopButton,
      }, reason: state.name);
      expect((look.border! as Border).top.width, state == CameraState.poor ? 4 : 3);
      await _shot(tester, 'zeichen-${state.name}');
    }
    handle.dispose();
  });

  testWidgets('a tap on the sign: standing it aligns, driving it says why not for 3 s', (tester) async {
    final watch = _Stated(camera)..stands = false;
    CameraWatch.instance = watch;
    await tester.pumpWidget(corner(const DriveBadges()));
    await tester.tap(find.byType(CameraSign));
    await tester.pump();
    expect(find.text(CameraTexts.alignLater), findsOneWidget);
    expect(find.byType(CameraAlignPage), findsNothing);
    expect(
      tester.getRect(find.text(CameraTexts.alignLater)).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(CameraSign)).bottom),
    );
    await _shot(tester, 'zeichen-fahrt-tippen');
    await tester.pump(CameraSign.laterFor);
    await tester.pump();
    expect(find.text(CameraTexts.alignLater), findsNothing);

    watch.change(() => watch.stands = true);
    await tester.tap(find.byType(CameraSign));
    await tester.pumpAndSettle();
    expect(find.byType(CameraAlignPage), findsOneWidget);
    // Why the camera sees poorly stands in the place of the hint.
    for (final (poor, words) in [
      (PoorSight.dark, CameraTexts.poorDark),
      (PoorSight.blurred, CameraTexts.poorBlurred),
      (PoorSight.slow, CameraTexts.poorSlow),
    ]) {
      watch.change(() => watch.sight = poor);
      await tester.pump();
      expect(find.text(words), findsOneWidget);
      expect(find.textContaining('Tippen stellt scharf'), findsNothing);
    }
    await _shot(tester, 'ausrichten-schlecht');
  });

  testWidgets('a word on the camera itself is dark, without the tick of an input', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(corner(MicBanner(mic: c.mic)));
    for (final text in [CameraTexts.aimed, CameraTexts.aimLater]) {
      expect(c.mic.tellAim(text), isTrue);
      await tester.pumpAndSettle();
      final pill = tester.widget<MicPill>(find.widgetWithText(MicPill, text));
      expect((pill.icon, pill.color), (Icons.photo_camera, ink));
      await _shot(tester, 'banner-${text == CameraTexts.aimed ? 'ausgerichtet' : 'im-stand'}');
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(MicPill), findsNothing);
    }
  });

  for (final (width, scale, look) in [(360.0, 1.0, Brightness.light), (240.0, 2.0, Brightness.dark)]) {
    testWidgets('the banner asks about a sign and "Ja" puts it in: $width x$scale', (tester) async {
      final handle = tester.ensureSemantics();
      SharedPreferences.setMockInitialValues({});
      final c = NaviController(
        location: TestLocation(),
        storage: StorageService(),
        voice: TestVoice(),
        speech: FakeSpeech(),
        keepAwake: TestKeepAwake(),
      );
      addTearDown(c.dispose);
      final mic = c.mic;
      await tester.pumpWidget(
        corner(
          SizedBox(
            width: width,
            child: Align(heightFactor: 1, child: MicBanner(mic: mic)),
          ),
          scale: scale,
          look: look,
        ),
      );
      mic.askSeen((kmh: 60, sign: null));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(CameraTexts.unsure('Tempo 60')), findsOneWidget);
      expect(find.bySemanticsLabel(CameraTexts.unsureSemantics('Tempo 60')), findsOneWidget);
      final sign = tester.getRect(find.byType(SpeedLimitSign));
      final button = tester.getRect(find.widgetWithText(TextButton, CameraTexts.accept));
      final banner = tester.getRect(find.byKey(const ValueKey('camera-question')));
      expect(sign.width, lessThanOrEqualTo(40));
      expect(button.width, greaterThanOrEqualTo(64));
      expect(button.height, greaterThanOrEqualTo(56));
      final last = tester.getRect(find.widgetWithText(TextButton, CameraTexts.refuse));
      expect(last.top, button.top, reason: 'side by side');
      expect(banner.right - last.right, closeTo(12, .1), reason: '"Nein" stands on every question');
      expect(button.overlaps(tester.getRect(find.text(CameraTexts.unsure('Tempo 60')))), isFalse);
      await _shot(tester, 'banner-frage-${width.toInt()}-$scale');
      await tester.tap(find.bySemanticsLabel(CameraTexts.acceptSemantics('Tempo 60')));
      await tester.pump();
      expect(mic.bannerAsks, isNull, reason: 'answered');
      await tester.pump(const Duration(seconds: 30));

      // Seen only shortly: "Nein" is an answer, too, and not hit by mistake.
      var refused = false;
      mic.askSeen((kmh: 30, sign: null), glimpsed: true, no: () => refused = true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final yes = tester.getRect(find.widgetWithText(TextButton, CameraTexts.accept));
      final no = tester.getRect(find.widgetWithText(TextButton, CameraTexts.refuse));
      expect(yes.inflate(7.9).overlaps(no.inflate(7.9)) && yes.top == no.top, isFalse, reason: 'apart');
      expect(no.shortestSide, greaterThanOrEqualTo(56));
      expect(no.top, yes.top, reason: 'side by side');
      await _shot(tester, 'banner-kurz-gesehen-${width.toInt()}-$scale');
      await tester.tap(find.bySemanticsLabel(CameraTexts.refuseSemantics('Tempo 30')));
      await tester.pump();
      expect((refused, mic.bannerAsks), (true, null));
      await tester.pump(const Duration(seconds: 30));
      handle.dispose();
    });
  }

  test('each sign the camera can ask about has a picture', () {
    for (final sign in SeenSign.values) {
      expect(cueOfSeen((kmh: null, sign: sign)), isNotNull, reason: sign.name);
    }
    expect(cueOfSeen((kmh: 30, sign: null)).kmh, 30);
  });

  test('the choice is saved', () {
    expect(jsonDecode(const MapViewSettings(cameraTest: true).encode()), containsPair('cameraTest', true));
  });
}
