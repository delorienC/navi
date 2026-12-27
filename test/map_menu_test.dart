import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/auto_close.dart';
import 'package:navi/widgets/map_menu.dart';

void main() {
  late AutoClose state;
  late List<String> taps;

  Widget app({Brightness brightness = Brightness.light}) => MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: MapMenu(
          state: state,
          entries: [
            MapMenuEntry(icon: Icons.volume_up, tooltip: 'Ton aus', keepOpen: true, onTap: () => taps.add('ton')),
            MapMenuEntry(icon: Icons.alt_route, tooltip: 'Übersicht', onTap: () => taps.add('route')),
          ],
        ),
      ),
    ),
  );

  setUp(() {
    state = AutoClose();
    taps = [];
  });
  tearDown(() => state.dispose());

  testWidgets('closed it is one 56 dp button, entries are not there', (tester) async {
    await tester.pumpWidget(app());
    expect(tester.getSize(find.byKey(const ValueKey('map-menu-toggle'))), const Size(56, 56));
    expect(find.text('Ton aus'), findsNothing);
  });

  testWidgets('a tap opens the entries downwards, a second tap closes them', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
    await tester.pumpAndSettle();
    final toggle = tester.getRect(find.byKey(const ValueKey('map-menu-toggle')));
    final first = tester.getRect(find.text('Ton aus'));
    final second = tester.getRect(find.text('Übersicht'));
    expect(first.top, greaterThan(toggle.bottom));
    expect(second.top, greaterThan(first.bottom));
    expect(find.byIcon(Icons.close), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Ton aus'), findsNothing);
  });

  testWidgets('it closes by itself after five minutes', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(find.text('Ton aus'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Ton aus'), findsNothing);
  });

  testWidgets('the sound entry works and keeps the menu open, others close it', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ton aus'));
    await tester.pumpAndSettle();
    expect(taps, ['ton']);
    expect(find.text('Übersicht'), findsOneWidget);
    await tester.tap(find.text('Übersicht'));
    await tester.pumpAndSettle();
    expect(taps, ['ton', 'route']);
    expect(find.text('Übersicht'), findsNothing);
  });

  testWidgets('every entry is at least 56 dp high and says what it does', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(brightness: Brightness.dark));
    await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
    await tester.pumpAndSettle();
    for (final e in find.byType(InkWell).evaluate()) {
      expect(tester.getSize(find.byElementPredicate((x) => x == e)).height, greaterThanOrEqualTo(56));
    }
    expect(find.bySemanticsLabel('Ton aus'), findsOneWidget);
    expect(find.bySemanticsLabel('Menü schließen'), findsOneWidget);
    state.close();
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('a switch entry shows its state and note, a tap runs it and keeps the menu open', (tester) async {
    var on = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => MapMenu(
              state: state,
              entries: [
                MapMenuEntry(
                  icon: Icons.cloud_off,
                  tooltip: 'Meldungen senden',
                  note: 'Gilt sofort',
                  on: on,
                  keepOpen: true,
                  onTap: () => set(() => on = !on),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Gilt sofort'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.text('Meldungen senden'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(state.open, isTrue);
    state.close();
  });
}
