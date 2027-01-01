import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/road_data.dart';
import 'package:navi/services/road_data/state_info.dart';
import 'package:navi/texts_road_data.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/osm_attribution.dart';
import 'package:navi/widgets/road_data_page.dart';

import 'support/flutter_fonts.dart';
import 'support/harness.dart';

/// A version without an address to load from, with two states on the phone.
class _Kept extends RoadData {
  _Kept() : super(base: '', list: () async => '');
  int looked = 0;

  void fill() {
    states = [
      StateInfo('bayern', 'Bayern', 200000000, const [], land: 5),
      StateInfo('hessen', 'Hessen', 10000000, const []),
      StateInfo('sachsen', 'Sachsen', 10000000, const []),
    ];
    present['hessen'] = (date: '2026-12-23', size: 10000000, land: false);
    present['bayern'] = (date: '2026-12-23', size: 200000000, land: false);
    notifyListeners();
  }

  @override
  Future<void> init() async => looked++;

  @override
  Future<void> delete(String id) async {
    present.remove(id);
    notifyListeners();
  }

  @override
  Future<void> deleteAll() async {
    present.clear();
    notifyListeners();
  }
}

void main() {
  late _Kept data;
  late RoadData before;
  setUp(() {
    before = RoadData.instance;
    RoadData.instance = data = _Kept();
  });
  tearDown(() => RoadData.instance = before);

  testWidgets('the app looks for states on the phone also without an address', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await settle();
      expect(data.looked, greaterThan(0));
    });
  });

  testWidgets('the entry in the sheet is there as long as a state is', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: (_) {}),
        ),
      ),
    );
    expect(find.text(RoadDataTexts.title), findsNothing);
    data.fill();
    await tester.pump();
    expect(find.text(RoadDataTexts.title), findsOneWidget);
    await data.deleteAll();
    await tester.pump();
    expect(find.text(RoadDataTexts.title), findsNothing);
  });

  testWidgets('the entry in the map menu and the licence too', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(roadDataMenuEntries(context), isEmpty);
    data.fill();
    expect(roadDataMenuEntries(context), hasLength(1));
    showSourcesDialog(context).ignore();
    await tester.pumpAndSettle();
    expect(find.textContaining('Lizenz ODbL 1.0. Bereitgestellt von Geofabrik'), findsOneWidget);
  });

  for (final (size, scale, dark) in const [
    (Size(360, 640), 1.0, false),
    (Size(360, 640), 2.0, false),
    (Size(412, 915), 1.0, true),
  ]) {
    testWidgets('page $size x$scale dark $dark: only what is there, to delete', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final shots = Platform.environment['NAVI_SHOTS'];
      if (shots != null) {
        await tester.runAsync(() async {
          for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
            final font = File('$flutterFonts/$n').readAsBytes().then(ByteData.sublistView);
            await (FontLoader(f)..addFont(font)).load();
          }
        });
      }
      data.fill();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: dark ? darkTheme() : lightTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const RoadDataPage(),
          ),
        ),
      );
      Future<void> shot(String name) async {
        expect(tester.takeException(), isNull, reason: name);
        if (shots == null) return;
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/loeschen-${size.width.toInt()}-$scale-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      Future<void> tap(Finder what) async {
        await tester.ensureVisible(what);
        await tester.pumpAndSettle();
        await tester.tap(what);
        await tester.pumpAndSettle();
      }

      await shot('zwei');
      expect(find.text(RoadDataTexts.onlyDelete), findsOneWidget);
      expect(find.text('Belegt: 210 MB'), findsOneWidget);
      for (final gone in [RoadDataTexts.intro, RoadDataTexts.allHint, RoadDataTexts.load, 'Sachsen']) {
        expect(find.text(gone), findsNothing);
      }
      expect(find.byType(FilledButton), findsNothing);
      await tester.scrollUntilVisible(find.text('ohne Karte, 200 MB'), 100);
      expect(find.text('ohne Karte, 200 MB'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('geladen, Stand 12.2026, 10 MB'), 100);
      await tap(find.text(RoadDataTexts.delete).last);
      expect(find.text('Hessen löschen?'), findsOneWidget);
      expect(find.text(RoadDataTexts.deleteForGoodBody), findsOneWidget);
      await shot('frage');
      await tap(find.text(RoadDataTexts.deleteConfirmYes).last);
      expect(data.present.keys, ['bayern']);
      await tester.scrollUntilVisible(find.text(RoadDataTexts.deleteAll), -100);
      await tap(find.text(RoadDataTexts.deleteAll));
      expect(find.text(RoadDataTexts.deleteAllForGoodBody('200 MB')), findsOneWidget);
      await shot('frage-alle');
      await tap(find.text(RoadDataTexts.deleteAll).last);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await shot('leer');
      expect(find.text(RoadDataTexts.onlyDeleteEmpty), findsOneWidget);
      expect(find.text(RoadDataTexts.deleteAll), findsNothing);
      expect(find.textContaining('Belegt'), findsNothing);
    });
  }
}
