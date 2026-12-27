import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/widgets/report_marker.dart';

RoadReport _ahead() => RoadReport(
  id: 'a',
  kind: ReportKind.roadworks,
  position: const LatLng(50, 10),
  madeAt: DateTime(2026, 12, 22),
  ahead: true,
);

void main() {
  test('the board text rounds to 100 m and keeps "2 km" together', () {
    expect(aheadBoardText(2000), 'in\u00A02\u00A0km');
    expect(aheadBoardText(1500), 'in\u00A01,5\u00A0km');
    expect(aheadBoardText(310), 'in\u00A0300\u00A0m');
    expect(aheadBoardText(40), 'in\u00A050\u00A0m');
  });

  testWidgets('announced roadworks show the board with the distance, others do not', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReportMarker(report: _ahead(), onTap: () {}, distance: 300),
          ),
        ),
      ),
    );
    expect(find.text('in\u00A0300\u00A0m'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReportMarker(report: _ahead().copyWith(ahead: false), onTap: () {}, distance: 300),
          ),
        ),
      ),
    );
    expect(find.textContaining('300'), findsNothing);
  });

  for (final (meters, text) in [
    (1000.0, 'in\u00A01\u00A0km'),
    (980.0, 'in\u00A01000\u00A0m'),
    (1100.0, 'in\u00A01,1\u00A0km'),
  ]) {
    testWidgets('the board for $meters m stands on one line in its marker, text 1.3', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              // The room the map gives the marker.
              child: SizedBox.square(
                dimension: reportMarkerSize + 8,
                child: ReportMarker(report: _ahead(), onTap: () {}, distance: meters),
              ),
            ),
          ),
        ),
      );
      final line = tester.renderObject<RenderParagraph>(find.text(text));
      final boxes = line.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length));
      expect(boxes.map((b) => b.top).toSet(), hasLength(1), reason: 'one line');
      expect(line.didExceedMaxLines, isFalse);
    });
  }
}
