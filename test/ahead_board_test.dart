import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/widgets/report_marker.dart';

RoadReport _ahead() => RoadReport(
    id: 'a', kind: ReportKind.roadworks, position: const LatLng(50, 10), madeAt: DateTime(2026, 12, 22), ahead: true);

void main() {
  test('the board text rounds to 100 m and keeps "2 km" together', () {
    expect(aheadBoardText(2000), 'in\u00A02\u00A0km');
    expect(aheadBoardText(1500), 'in\u00A01,5\u00A0km');
    expect(aheadBoardText(310), 'in\u00A0300\u00A0m');
    expect(aheadBoardText(40), 'in\u00A050\u00A0m');
  });

  testWidgets('announced roadworks show the board with the distance, others do not', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(child: ReportMarker(report: _ahead(), onTap: () {}, distance: 300)))));
    expect(find.text('in\u00A0300\u00A0m'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: ReportMarker(report: _ahead().copyWith(ahead: false), onTap: () {}, distance: 300)))));
    expect(find.textContaining('300'), findsNothing);
  });
}
