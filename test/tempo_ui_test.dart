import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/models.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/widgets/breathe.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

Widget _app(Widget child, {Size? size}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size ?? const Size(412, 915)),
        child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the bar at the bottom shows only the arrival, no signs and no slider', (tester) async {
    final route = RoutingService.parseOsrm(osrmNorth(), TravelMode.foot).first;
    await tester.pumpWidget(_app(NavigationBottomBar(nav: null, route: route, simulating: false)));
    expect(find.textContaining('Ankunft'), findsOneWidget);
    expect(find.text('Beenden'), findsNothing);
  });

  group('blinking sign', () {
    testWidgets('breathes: the opacity goes down and back within a second', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Breathe(active: true, child: SizedBox(width: 20, height: 20))));
      await tester.pump(const Duration(milliseconds: 500));
      final low = tester.widget<Opacity>(find.byType(Opacity)).opacity;
      expect(low, closeTo(0.35, 0.01));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, closeTo(1, 0.01));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('with reduced motion it stays still on a calm amber background', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Breathe(active: true, child: SizedBox(width: 20, height: 20)))));
      expect(find.byType(Opacity), findsNothing);
      final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox).first);
      expect((box.decoration as BoxDecoration).color, calmAmber);
    });

    testWidgets('the sign of the head-up view gets an amber ring', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Center(child: SpeedLimitSign(kmh: 70, blinking: true))));
      final ring = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.border)
          .whereType<Border>()
          .single;
      expect(ring.top.color, warnAmber);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
