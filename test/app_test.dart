import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  testWidgets('Startbildschirm zeigt Karte und Suchleiste', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      expect(find.text('Hier suchen'), findsOneWidget);
      expect(find.byTooltip('Mein Standort'), findsOneWidget);
    });
  });
}
