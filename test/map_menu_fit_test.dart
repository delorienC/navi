import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/auto_close.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/map_menu.dart';

void main() {
  late AutoClose state;
  setUp(() => state = AutoClose());
  tearDown(() => state.dispose());
  Future<void> end(WidgetTester tester) async {
    state.close();
    await tester.pumpAndSettle();
  }

  final labels = ['Ton aus', 'Übersicht', Texts.menuHeadUp, Texts.menuMapView];

  Widget app({double scale = 1.0}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(
      body: Builder(
        builder: (context) => Stack(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: MapMenu(
                state: state,
                entries: [
                  for (final l in labels)
                    MapMenuEntry(icon: Icons.tune, tooltip: l, onTap: () {}),
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomRight,
              child: TextButton(
                onPressed: () => showGeneralDialog<void>(
                  context: context,
                  barrierDismissible: true,
                  barrierLabel: 'x',
                  pageBuilder: (_, _, _) =>
                      const Center(child: Text('Auswahl')),
                ),
                child: const Text('Tempo'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  for (final size in [const Size(2424, 1080), const Size(1080, 2424)]) {
    testWidgets(
      'labels are fully readable at ${size.width.toInt()}x${size.height.toInt()}, text 130 %',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(scale: 1.3));
        state.openNow();
        await tester.pumpAndSettle();
        for (final l in labels) {
          final finder = find.text(l);
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          expect(paragraph.didExceedMaxLines, isFalse, reason: l);
          final box = tester.getRect(finder);
          expect(box.right, lessThanOrEqualTo(size.width / 3), reason: l);
          // Every line of the label has the room it needs: no word is cut.
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: l.length),
          );
          expect(
            boxes.every((b) => b.right <= box.width + 0.5),
            isTrue,
            reason: l,
          );
        }
        await end(tester);
      },
    );
  }

  testWidgets('the menu closes when a window opens over the map', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    state.openNow();
    await tester.pumpAndSettle();
    expect(find.text('Übersicht'), findsOneWidget);
    await tester.tap(find.text('Tempo'));
    await tester.pumpAndSettle();
    expect(state.open, isFalse);
    expect(find.text('Übersicht'), findsNothing);
    expect(find.text('Auswahl'), findsOneWidget);
  });
}
