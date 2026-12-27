import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/widgets/action_button.dart';
import 'package:navi/widgets/ahead_sign.dart';
import 'package:navi/widgets/report_marker.dart';
import 'package:navi/widgets/speed_widgets.dart';

/// The number as on the road sign: digits 0.44 of the diameter.
void expectRoadSignNumber(WidgetTester tester, String text, double diameter) {
  final style = tester.widget<Text>(find.text(text)).style!;
  expect(style.fontSize! * digitHeightOfFont / diameter, closeTo(limitDigitHeight, 0.01), reason: text);
  expect(tester.widget<LimitNumber>(find.byType(LimitNumber)).size, diameter);
}

/// The font of the phone: the square test font is twice as wide.
Future<void> _loadRoboto() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final file in ['Roboto-Regular.ttf', 'Roboto-Black.ttf']) {
    loader.addFont(Future.value(ByteData.view(File('$dir/$file').readAsBytesSync().buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadRoboto);
  testWidgets('the small limit on the button has the number of a road sign', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 80,
              height: 64,
              child: ActionButton(
                icon: Icons.speed,
                label: 'Tempolimit',
                semanticsLabel: 'Tempolimit',
                fill: Colors.white,
                foreground: Colors.black,
                badge: '70',
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    expectRoadSignNumber(tester, '70', 28);
    expect(tester.getSize(find.byType(ActionButton)), const Size(80, 64));
  });

  testWidgets('the small limit on announced roadworks too', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReportMarker(
              report: RoadReport(
                id: 'a',
                kind: ReportKind.roadworks,
                position: const LatLng(50, 10),
                madeAt: DateTime(2026, 12, 22),
                kmh: 60,
              ),
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    expectRoadSignNumber(tester, '60', 24);
  });

  testWidgets('the small limit in the strip too, with and without the blue ring', (tester) async {
    for (final own in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AheadSign(hint: AheadHint(AheadSpot('a', AheadKind.limit, 200, kmh: 70, own: own), 120)),
            ),
          ),
        ),
      );
      expectRoadSignNumber(tester, '70', own ? 24 : 28);
      expect(tester.getSize(find.byType(AheadSign)), const Size(28, 28));
    }
  });
}
