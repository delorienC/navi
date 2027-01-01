import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/signs_reset.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/signs_backup.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/texts_reset.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/signs_reset_group.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';
import 'support/flutter_fonts.dart';
import 'support/memory_dir.dart';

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

void main() {
  setUpAll(() async {
    final loader = FontLoader('Roboto');
    for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
      loader.addFont(Future.value(ByteData.view(File('$flutterFonts/$f').readAsBytesSync().buffer)));
    }
    await loader.load();
  });

  for (final (size, scale, look) in [
    (const Size(360, 640), 1.0, Brightness.light),
    (const Size(412, 915), 2.0, Brightness.dark),
    (const Size(915, 412), 1.0, Brightness.light),
  ]) {
    testWidgets('the marked signs are forgotten after a question and come back $size x$scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final gate = TownGate(const LatLng(51, 10), 0).encode();
      SharedPreferences.setMockInitialValues({
        'town_gates': [gate],
      });
      final c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        storage: StorageService(),
        voice: TestVoice(),
        speech: FakeSpeech(),
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []}))),
      );
      final dir = MemoryDir();
      await tester.pumpWidget(
        MaterialApp(
          theme: look == Brightness.dark ? darkTheme() : lightTheme(),
          home: Scaffold(
            body: MapViewPanel(
              settings: const MapViewSettings(),
              onChanged: (_) {},
              reset: SignsResetGroup(SignsReset(c, backup: SignsBackup(dir: dir))),
            ),
          ),
        ),
      );
      Future<List<TownGate>> gates() => StorageService().townGates();
      final name = 'zurueck-${size.width.toInt()}x${size.height.toInt()}-$scale-${look.name}';
      final reset = find.widgetWithText(OutlinedButton, ResetTexts.button), back = find.textContaining('zurückholen');
      await tester.pumpAndSettle();
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      expect(tester.getSize(reset).height, greaterThanOrEqualTo(56));
      expect(back, findsNothing);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      await tester.tap(find.text(ResetTexts.cancel));
      await tester.pumpAndSettle();
      expect(await gates(), hasLength(1));

      dir.failWrites = true;
      await tester.tap(reset);
      await tester.pumpAndSettle();
      await tester.tap(find.text(ResetTexts.confirm));
      await tester.pumpAndSettle();
      expect(find.text(ResetTexts.failed), findsOneWidget);
      expect(await gates(), hasLength(1));
      dir.failWrites = false;

      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      await tester.tap(find.text(ResetTexts.confirm));
      await tester.pumpAndSettle();
      expect(await gates(), isEmpty);
      await tester.ensureVisible(find.text(ResetTexts.done));
      await tester.pumpAndSettle();
      await _shot(tester, '$name-fertig');

      c.applyPosition(const LatLng(50, 10), speed: 9);
      await tester.pump();
      expect(tester.widget<OutlinedButton>(reset).onPressed, isNull, reason: 'not while it rolls');
      expect(find.text(ResetTexts.onlyStanding), findsOneWidget);
      await tester.ensureVisible(find.text(ResetTexts.onlyStanding));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, '$name-gesperrt');
      c.applyPosition(const LatLng(50, 10));
      await tester.pumpAndSettle();
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect((await gates()).single.encode(), gate);
      expect(find.text(ResetTexts.broughtBack), findsOneWidget);
      expect(back, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
