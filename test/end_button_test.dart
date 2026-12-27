import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/end_button.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  home: Scaffold(
    body: Align(alignment: Alignment.bottomRight, child: child),
  ),
);

void main() {
  late List<int> ends;
  setUp(() => ends = []);

  testWidgets('a tap asks first and ends nothing', (tester) async {
    await tester.pumpWidget(_app(EndButton(onEnd: () => ends.add(1))));
    await tester.tap(find.byType(EndButton));
    await tester.pumpAndSettle();
    expect(find.text('Navigation beenden?'), findsOneWidget);
    expect(ends, isEmpty);
  });

  testWidgets('"Nein, weiterfahren" keeps navigating', (tester) async {
    await tester.pumpWidget(_app(EndButton(onEnd: () => ends.add(1))));
    await tester.tap(find.byType(EndButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nein, weiterfahren'));
    await tester.pumpAndSettle();
    expect(find.text('Navigation beenden?'), findsNothing);
    expect(ends, isEmpty);
  });

  testWidgets('a tap next to the dialog keeps navigating', (tester) async {
    await tester.pumpWidget(_app(EndButton(onEnd: () => ends.add(1))));
    await tester.tap(find.byType(EndButton));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('Navigation beenden?'), findsNothing);
    expect(ends, isEmpty);
  });

  testWidgets('"Ja, beenden" ends the navigation exactly once', (tester) async {
    await tester.pumpWidget(_app(EndButton(onEnd: () => ends.add(1))));
    await tester.tap(find.byType(EndButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ja, beenden'));
    await tester.pumpAndSettle();
    expect(ends, hasLength(1));
    expect(find.text('Navigation beenden?'), findsNothing);
  });

  testWidgets('the safe answer is first and both answers are at least 56 dp high', (tester) async {
    await tester.pumpWidget(_app(EndButton(onEnd: () => ends.add(1))));
    await tester.tap(find.byType(EndButton));
    await tester.pumpAndSettle();
    final no = tester.getRect(find.widgetWithText(FilledButton, 'Nein, weiterfahren'));
    final yes = tester.getRect(find.widgetWithText(FilledButton, 'Ja, beenden'));
    expect(no.left, lessThan(yes.left));
    expect(no.height, greaterThanOrEqualTo(56));
    expect(yes.height, greaterThanOrEqualTo(56));
  });

  testWidgets('the button is round, 56 dp, and a screen reader can use it', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(EndButton(onEnd: () => ends.add(1))));
    expect(tester.getSize(find.byType(EndButton)), const Size(56, 56));
    tester.semantics.tap(find.semantics.byLabel(RegExp('Navigation beenden')));
    await tester.pumpAndSettle();
    expect(find.text('Navigation beenden?'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('in the dark mode the button has an outline', (tester) async {
    await tester.pumpWidget(_app(EndButton(onEnd: () {}), brightness: Brightness.dark));
    final m = tester.widget<Material>(
      find.descendant(of: find.byType(EndButton), matching: find.byType(Material)).first,
    );
    expect((m.shape as CircleBorder).side.width, 2);
  });
}
