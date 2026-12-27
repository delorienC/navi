import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/breathe.dart';
import 'package:navi/widgets/drive_hint_badge.dart';
import 'package:navi/widgets/legend_sheet.dart';

void main() {
  test('the brake hint wins over the curve hint', () {
    expect(driveHintOf(curve: true, brake: true), DriveHint.brake);
    expect(driveHintOf(curve: true, brake: false), DriveHint.curve);
    expect(driveHintOf(curve: false, brake: false), isNull);
  });

  testWidgets('the brake badge pulses and is read out, the curve badge is calm', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: DriveHintBadge(hint: DriveHint.brake)),
      ),
    );
    expect(find.bySemanticsLabel(Texts.brakeHintLabel), findsOneWidget);
    expect(find.byType(HazardSymbol), findsOneWidget);
    expect(tester.widget<Breathe>(find.byType(Breathe)).active, isTrue);
    expect(tester.getSize(find.byType(DriveHintBadge)), const Size(64, 64));

    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: DriveHintBadge(hint: DriveHint.curve)),
      ),
    );
    expect(find.bySemanticsLabel(Texts.curveHintLabel), findsOneWidget);
    expect(find.byType(Breathe), findsNothing);
  });

  testWidgets('the badge lets taps through to the map', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GestureDetector(
          onTap: () => taps++,
          child: const ColoredBox(
            color: Colors.white,
            child: Center(child: DriveHintBadge(hint: DriveHint.curve)),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DriveHintBadge), warnIfMissed: false);
    expect(taps, 1);
  });

  testWidgets('the legend explains both hints', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) =>
              TextButton(onPressed: () => showLegend(ctx, trafficUnavailable: false), child: const Text('open')),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(Texts.legendCurve), findsOneWidget);
    expect(find.text(Texts.legendBrake), findsOneWidget);
    expect(find.text(Texts.legendSensorNote), findsOneWidget);
  });
}
