import 'package:flutter_test/flutter_test.dart';
import 'package:navi/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Startbildschirm zeigt Karte und Suchleiste', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const NaviApp());
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Hier suchen'), findsOneWidget);
    expect(find.byTooltip('Mein Standort'), findsOneWidget);
  });
}
