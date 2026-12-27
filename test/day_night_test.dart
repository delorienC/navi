import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/day_night.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/navi_map.dart';

import 'support/harness.dart';

void main() {
  const berlin = LatLng(52.52, 13.405);
  final noon = DayNight.clock;
  var now = DateTime.utc(2026, 12, 25, 12);
  setUp(() {
    now = DateTime.utc(2026, 12, 25, 12);
    DayNight.clock = () => now;
  });
  tearDown(() => DayNight.clock = noon);

  testWidgets('dark at sunset, light at sunrise, without anybody touching it', (tester) async {
    final n = DayNight()..at = berlin;
    final seen = <bool>[];
    n.addListener(() => seen.add(n.value));
    Future<void> at(DateTime t) {
      now = t;
      return tester.pump(const Duration(seconds: 21));
    }

    expect(n.value, isFalse);
    // Christmas Day in Berlin: down at 15:57, up again at 8:16 (MEZ).
    await at(DateTime.utc(2026, 12, 25, 14, 53));
    expect(n.value, isFalse);
    await at(DateTime.utc(2026, 12, 25, 15, 1));
    expect(n.value, isTrue);
    await at(DateTime.utc(2026, 12, 26, 7, 12));
    expect(n.value, isTrue);
    await at(DateTime.utc(2026, 12, 26, 7, 20));
    expect(n.value, isFalse);
    expect(seen, [true, false], reason: 'once each');
    n.dispose();
  });

  testWidgets('the place counts, and without one the middle of Germany', (tester) async {
    now = DateTime.utc(2026, 12, 25, 15, 10); // dark in Berlin, light in Aachen
    final n = DayNight()..at = berlin;
    expect(n.value, isTrue);
    n.at = null;
    expect(n.value, isTrue, reason: 'the last place stays');
    final west = DayNight()..at = const LatLng(50.775, 6.083);
    expect(west.value, isFalse);
    now = DateTime.utc(2026, 12, 25, 22);
    final unknown = DayNight();
    expect(unknown.value, isTrue);
    for (final d in [n, west, unknown]) {
      d.dispose();
    }
  });

  testWidgets('always and never do not ask the sun', (tester) async {
    final n = DayNight()..choice = NightMap.always;
    expect(n.value, isTrue);
    n.choice = NightMap.never;
    now = DateTime.utc(2026, 12, 25, 23);
    await tester.pump(const Duration(seconds: 21));
    expect(n.value, isFalse);
    n.dispose();
  });

  testWidgets('the sheet says when it changes, only if it does so by itself', (tester) async {
    final n = DayNight()..at = berlin;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: (_) {}, night: n),
        ),
      ),
    );
    expect(find.textContaining('Heute dunkel ab '), findsOneWidget);
    now = DateTime.utc(2026, 12, 25, 20);
    await tester.pump(const Duration(seconds: 21));
    await tester.pump();
    expect(find.textContaining('Wieder hell ab '), findsOneWidget);
    await tester.tap(find.text(Texts.mapNightNever));
    await tester.pump();
    expect(find.textContaining('Wieder hell ab '), findsNothing);
    await tester.pumpWidget(const SizedBox());
    n.dispose();
  });

  testWidgets('at sunset the map, the panels and the clock of the phone change together', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      gps.positions.add(fix(50, 10));
      await settle();
      Brightness panels() => Theme.of(tester.element(find.byType(NaviMap))).brightness;
      SystemUiOverlayStyle bars() => tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.descendant(of: find.byType(NaviMap), matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>)),
          )
          .value;
      expect((panels(), bars().statusBarIconBrightness), (Brightness.light, Brightness.dark));
      now = DateTime.utc(2026, 12, 25, 20);
      await tester.pump(const Duration(seconds: 21));
      await settle();
      expect((panels(), bars().statusBarIconBrightness), (Brightness.dark, Brightness.light));
    });
  });
}
