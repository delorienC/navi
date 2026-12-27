import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/widgets/ahead_sign.dart';
import 'package:navi/widgets/tempo_sign.dart';

void main() {
  Widget host(AheadSpot spot) => MaterialApp(
    home: Scaffold(
      body: Center(child: AheadSign(hint: AheadHint(spot, 120))),
    ),
  );

  testWidgets('a map limit shows its number without the blue ring', (tester) async {
    await tester.pumpWidget(host(const AheadSpot('a', AheadKind.limit, 200, kmh: 70)));
    expect(find.text('70'), findsOneWidget);
    expect(tester.widget<Container>(find.byType(Container).first).foregroundDecoration, isNull);
  });

  testWidgets('the own limit has the blue ring', (tester) async {
    await tester.pumpWidget(host(const AheadSpot('a', AheadKind.limit, 200, kmh: 70, own: true)));
    expect(tester.widget<Container>(find.byType(Container).first).foregroundDecoration, isNotNull);
  });

  testWidgets('the end of a limit shows the lifting sign, not tappable', (tester) async {
    await tester.pumpWidget(host(const AheadSpot('a', AheadKind.limitEnds, 200, own: true)));
    expect(find.byType(TempoSign), findsOneWidget);
    expect(find.text('70'), findsNothing);
    expect(
      tester
          .widget<IgnorePointer>(find.ancestor(of: find.byType(TempoSign), matching: find.byType(IgnorePointer)).first)
          .ignoring,
      isTrue,
    );
  });
}
