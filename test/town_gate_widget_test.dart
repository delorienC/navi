import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/widgets/map_signs.dart';
import 'package:navi/widgets/sign_groups_layer.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/town_sign.dart';

Widget _map(List<TownGate> gates, double? heading) => MaterialApp(
      home: FlutterMap(
        options: const MapOptions(initialCenter: LatLng(50, 10), initialZoom: 16),
        children: [SignGroupsLayer(signs: [for (final g in gates.reversed) gateSign(g, heading)])],
      ),
    );

void main() {
  group('the border signs on the map', () {
    testWidgets('driving into the town: plain sign; driving out: crossed', (tester) async {
      const g = TownGate(LatLng(50, 10), 0);
      await tester.pumpWidget(_map(const [g], 0));
      expect(tester.widget<TownSign>(find.byType(TownSign)).ended, isFalse);
      expect(find.bySemanticsLabel('Ortsgrenze, Anfang'), findsOneWidget);
      await tester.pumpWidget(_map(const [g], 180));
      expect(tester.widget<TownSign>(find.byType(TownSign)).ended, isTrue);
      expect(find.bySemanticsLabel('Ortsgrenze, Ende'), findsOneWidget);
      await tester.pumpWidget(_map(const [g], null));
      expect(tester.widget<TownSign>(find.byType(TownSign)).ended, isFalse);
    });

    testWidgets('two borders in one group: only the newest shows, 32 dp wide', (tester) async {
      await tester.pumpWidget(_map(const [TownGate(LatLng(50, 10), 0), TownGate(LatLng(50.00005, 10), 0)], 0));
      expect(find.byType(TownSign), findsOneWidget);
      expect(tester.getSize(find.byType(TownSign)).width, 32);
      // about 38 dp apart
      await tester.pumpWidget(_map(const [TownGate(LatLng(50, 10), 0), TownGate(LatLng(50.000525, 10), 0)], 0));
      expect(find.byType(TownSign), findsOneWidget);
      await tester.pumpWidget(_map(const [TownGate(LatLng(50, 10), 0), TownGate(LatLng(50.01, 10), 0)], 0));
      expect(find.byType(TownSign), findsNWidgets(1)); // the second lies off the screen
    });
  });

  group('the big sign when the town begins by itself', () {
    Widget sign({int pulseId = 0, bool reduced = false, String? liftLabel, bool lifted = false}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Center(
                child: MapLimitSign(
                    limit: lifted ? null : 50,
                    town: true,
                    pulseId: pulseId,
                    lifted: lifted,
                    liftId: 1,
                    liftLabel: liftLabel)),
          ),
        );

    testWidgets('the badge pulses once to 1.4 times and back in 600 ms', (tester) async {
      await tester.pumpWidget(sign(pulseId: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_scaleOfBadge(tester), closeTo(1.4, 0.05));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_scaleOfBadge(tester), closeTo(1.0, 0.05));
      expect(find.bySemanticsLabel('Ortschaft beginnt'), findsOneWidget);
    });

    testWidgets('a town said by the driver does not pulse', (tester) async {
      await tester.pumpWidget(sign());
      await tester.pump(const Duration(milliseconds: 300));
      expect(_scaleOfBadge(tester), 1.0);
      expect(find.bySemanticsLabel('Ortschaft, hier gilt 50'), findsOneWidget);
    });

    testWidgets('with reduced motion it does not pulse', (tester) async {
      await tester.pumpWidget(sign(pulseId: 1, reduced: true));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_scaleOfBadge(tester), 1.0);
    });

    testWidgets('the lifting sign of a town that ended says so', (tester) async {
      await tester.pumpWidget(sign(lifted: true, liftLabel: 'Ortschaft zu Ende'));
      expect(find.bySemanticsLabel('Ortschaft zu Ende'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}

double _scaleOfBadge(WidgetTester tester) {
  final finder = find.ancestor(of: find.byType(TownSign), matching: find.byType(Transform));
  if (finder.evaluate().isEmpty) return 1.0;
  return tester.widget<Transform>(finder.first).transform.getMaxScaleOnAxis();
}
