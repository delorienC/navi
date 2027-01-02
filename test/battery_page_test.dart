import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/battery_use.dart';
import 'package:navi/logic/battery_watch.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/texts_battery.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/battery_page.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/flutter_fonts.dart';

const UseState _map = (view: UseView.map, mic: false, camera: false);
const UseState _mapMic = (view: UseView.map, mic: true, camera: false);
const UseState _head = (view: UseView.headUp, mic: true, camera: false);

final _shots = Platform.environment['NAVI_SHOTS'];

DriveUse _drive(int day, {double plugged = 0, Map<UseState, UsePart>? parts}) => DriveUse(
  DateTime(2026, 12, day, 9, 5),
  pluggedSeconds: plugged,
  parts: parts ?? {_map: const UsePart(1500, 5), _mapMic: const UsePart(900, 4.5)},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the map view leads to the page', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: (_) {}),
        ),
      ),
    );
    await tester.ensureVisible(find.text(BatteryTexts.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(BatteryTexts.title));
    await tester.pumpAndSettle();
    expect(find.byType(BatteryPage), findsOneWidget);
    expect(find.text(BatteryTexts.empty), findsOneWidget);
  });

  testWidgets('numbers, cable and deleting', (tester) async {
    tester.view.physicalSize = const Size(412, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    final w = BatteryWatch()
      ..drives = [_drive(28, plugged: 600), _drive(27, plugged: 1800, parts: {})]
      ..current = _drive(29, parts: {_head: const UsePart(3600, 21.04)});
    await tester.pumpWidget(MaterialApp(home: BatteryPage(watch: w)));
    expect(find.text('21,0 % je Stunde'), findsNWidgets(2), reason: 'now and head-up');
    expect(find.text('9,5 % in 40 Min. · 14,3 % je Stunde'), findsOneWidget);
    expect(find.text(BatteryTexts.pluggedPart('10 Min.')), findsOneWidget);
    expect(find.text(BatteryTexts.pluggedWhole), findsOneWidget);
    expect(find.text('12,0 % je Stunde'), findsNWidgets(1), reason: 'microphone off');
    expect(find.bySemanticsLabel(RegExp('21,0 Prozent Akku in 1 Stunde verbraucht')), findsOneWidget);
    handle.dispose();
    await tester.tap(find.text(BatteryTexts.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(BatteryTexts.deleteYes));
    await tester.pumpAndSettle();
    expect(w.drives, isEmpty);
    expect(find.text(BatteryTexts.last), findsNothing);
    expect(find.text(BatteryTexts.current), findsOneWidget);
  });

  for (final (size, scale, dark) in const [
    (Size(360, 640), 1.0, false),
    (Size(412, 915), 1.0, false),
    (Size(412, 915), 1.0, true),
    (Size(360, 1700), 2.0, false),
    (Size(915, 412), 1.0, false),
  ]) {
    testWidgets('page $size x$scale dark $dark fits', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (_shots != null) {
        await tester.runAsync(() async {
          for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
            await (FontLoader(f)..addFont(File('$flutterFonts/$n').readAsBytes().then(ByteData.sublistView))).load();
          }
        });
      }
      final key = GlobalKey();
      Future<void> show(String name, BatteryWatch w) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: dark ? darkTheme() : lightTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: BatteryPage(key: ValueKey(name), watch: w),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        if (_shots == null) return;
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/akku-${size.width.toInt()}x${size.height.toInt()}-$scale-$dark-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await show('leer', BatteryWatch());
      await show(
        'voll',
        BatteryWatch()
          ..drives = [_drive(28, plugged: 600), _drive(27, plugged: 1800, parts: {})]
          ..current = _drive(29, parts: {_head: const UsePart(1260, 5.1)}),
      );
      await show('kabel', BatteryWatch()..current = _drive(29, plugged: 900, parts: {}));
    });
  }
}
