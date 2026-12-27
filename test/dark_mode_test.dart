import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/main.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/speed_widgets.dart';

import 'support/harness.dart';

Color? _barColor(WidgetTester tester) => tester
    .widget<Material>(find.descendant(of: find.byType(NavigationBottomBar), matching: find.byType(Material)).first)
    .color;

ThemeMode? _mode(WidgetTester tester) => tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;

Future<void> _startDriving(WidgetTester tester, FakeGeolocator gps, Future<void> Function() settle) async {
  gps.positions.add(fix(50, 10));
  await settle();
  tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
    const TapPosition(Offset.zero, Offset.zero),
    const LatLng(50.01, 10),
  );
  await settle();
  await tester.tap(find.text('Starten'));
  await settle();
}

void main() {
  testWidgets('Dunkel: the bar is dark, the choice is saved and read at the next start', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      await _startDriving(tester, gps, settle);
      expect(_barColor(tester), Colors.white);
      await openMenu(tester, settle);
      await tester.ensureVisible(find.text(Texts.menuMapView)); // the menu scrolls
      await settle();
      await tester.tap(find.text(Texts.menuMapView));
      await settle();
      await tester.ensureVisible(find.text(Texts.appearanceDark));
      await tester.tap(find.text(Texts.appearanceDark));
      await settle();
      expect(_mode(tester), ThemeMode.dark);
      expect(_barColor(tester), darkSurface);
      expect((await StorageService().mapView()).appearance, Appearance.dark);

      // A new start: the saved choice is used without touching anything.
      await tester.pumpWidget(NaviApp(key: UniqueKey()));
      await settle();
      expect(_mode(tester), ThemeMode.dark);
    });
  });

  testWidgets('Hell stays light even when the phone is dark', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await StorageService().setMapView(const MapViewSettings(appearance: Appearance.light));
      await tester.pumpWidget(NaviApp(key: UniqueKey()));
      await settle();
      await _startDriving(tester, gps, settle);
      expect(_barColor(tester), Colors.white);
    });
  });

  testWidgets('Automatisch follows the phone', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(NaviApp(key: UniqueKey()));
      await settle();
      expect(_mode(tester), ThemeMode.system);
      await _startDriving(tester, gps, settle);
      expect(_barColor(tester), darkSurface);
    });
  });

  testWidgets('a speed limit sign is white with a red ring in the dark theme too', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme(),
        home: const Scaffold(body: Center(child: SpeedLimitSign(kmh: 50))),
      ),
    );
    final sign = tester.widget<Material>(
      find.descendant(of: find.byType(SpeedLimitSign), matching: find.byType(Material)).first,
    );
    expect(sign.color, Colors.white);
    final ring = tester.widget<Container>(
      find.descendant(of: find.byType(SpeedLimitSign), matching: find.byType(Container)).first,
    );
    expect(((ring.decoration as BoxDecoration).border as Border).top.color, const Color(0xFFD93025));
  });

  testWidgets('the choice row offers Hell, Dunkel, Automatisch', (tester) async {
    final seen = <MapViewSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme(),
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: seen.add),
        ),
      ),
    );
    for (final t in [Texts.appearanceLight, Texts.appearanceDark, Texts.appearanceSystem]) {
      // The night map has an "Automatisch" too.
      final field = find.descendant(of: find.byType(SegmentedButton<Appearance>), matching: find.text(t));
      await tester.ensureVisible(field);
      expect(field, findsOneWidget);
    }
    await tester.tap(find.text(Texts.appearanceDark));
    await tester.pump();
    expect(seen.last.appearance, Appearance.dark);
    expect(find.bySemanticsLabel(Texts.appearanceDarkLabel), findsOneWidget);
  });
}
