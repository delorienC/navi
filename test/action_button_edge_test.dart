import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/action_button.dart';

void main() {
  for (final hint in [null, 'Sag: Limit 50']) {
    testWidgets('the texts keep clear of the ring of a button in force, hint: $hint', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 60,
              height: 56,
              child: ActionButton(
                icon: Icons.speed,
                label: 'Tempolimit',
                semanticsLabel: 'Tempolimit',
                fill: Colors.white,
                foreground: Colors.black,
                active: true,
                hint: hint,
                onTap: () {},
              ),
            ),
          ),
        ),
      );
      final button = tester.getRect(find.byType(ActionButton));
      for (final text in ['Tempolimit', ?hint]) {
        final r = tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(FittedBox)).first);
        // 3 dp ring and 2 dp of air
        expect(r.left - button.left, greaterThanOrEqualTo(5), reason: text);
        expect(button.right - r.right, greaterThanOrEqualTo(5), reason: text);
      }
    });
  }
}
