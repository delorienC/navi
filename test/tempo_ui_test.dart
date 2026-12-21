import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/widgets/breathe.dart';
import 'package:navi/widgets/end_slider.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/speed_sign_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _handle = ValueKey('end-slider-handle');

Widget _app(Widget child, {Size? size}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size ?? const Size(412, 915)),
        child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
      ),
    );

Map<String, Object> _way(int id, double from, double to, String maxspeed) => {
      'type': 'way',
      'id': id,
      'tags': {'highway': 'primary', 'maxspeed': maxspeed},
      'geometry': [
        for (var i = 0; i <= 10; i++) {'lat': from + (to - from) * i / 10, 'lon': 10.0}
      ],
    };

SpeedWatch _watch(void Function() onChange, DateTime Function() now) => SpeedWatch(
      OverpassService(
          client: MockClient((_) async => jsonResponse({
                'elements': [_way(1, 50.0, 50.009, '100'), _way(2, 50.009, 50.018, '70')]
              })),
          wait: (_) async {}),
      storage: StorageService(),
      now: now,
      onChange: onChange,
      blinkFor: const Duration(seconds: 10),
    )..start(RoutingService.parseOsrm(osrmNorth(ref: 'A 8'), TravelMode.car).first);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('EndSlider', () {
    Future<(TestGesture, double Function())> grab(WidgetTester tester, List<int> ends) async {
      await tester.pumpWidget(_app(EndSlider(onEnd: () => ends.add(1))));
      final handle = find.byKey(_handle);
      final bar = tester.getRect(find.byType(EndSlider));
      final start = tester.getCenter(handle).dx;
      final travel = bar.width - 48 - 8;
      final gesture = await tester.startGesture(tester.getCenter(handle));
      return (gesture, () => (tester.getCenter(handle).dx - start) / travel);
    }

    Future<void> dragTo(WidgetTester tester, TestGesture g, double Function() at, double share) async {
      while (at() < share) {
        await g.moveBy(const Offset(2, 0));
        await tester.pump();
      }
    }

    testWidgets('letting go at 89 percent does nothing and the handle springs back', (tester) async {
      final ends = <int>[];
      final (g, at) = await grab(tester, ends);
      await dragTo(tester, g, at, 0.89);
      expect(at(), lessThan(0.9));
      await g.up();
      await tester.pumpAndSettle();
      expect(ends, isEmpty);
      expect(at(), closeTo(0, 0.001));
    });

    testWidgets('letting go at 91 percent ends the navigation', (tester) async {
      final ends = <int>[];
      final (g, at) = await grab(tester, ends);
      await dragTo(tester, g, at, 0.91);
      await g.up();
      await tester.pumpAndSettle();
      expect(ends, hasLength(1));
    });

    testWidgets('a fast fling to the middle does not end it', (tester) async {
      final ends = <int>[];
      await tester.pumpWidget(_app(EndSlider(onEnd: () => ends.add(1))));
      await tester.fling(find.byKey(_handle), const Offset(150, 0), 5000);
      await tester.pumpAndSettle();
      expect(ends, isEmpty);
    });

    testWidgets('a tap on the bar or the handle does nothing, a drag on the bar neither',
        (tester) async {
      final ends = <int>[];
      await tester.pumpWidget(_app(EndSlider(onEnd: () => ends.add(1))));
      await tester.tap(find.byKey(_handle));
      await tester.tapAt(tester.getCenter(find.byType(EndSlider)));
      await tester.dragFrom(tester.getCenter(find.byType(EndSlider)), const Offset(400, 0));
      await tester.pumpAndSettle();
      expect(ends, isEmpty);
    });

    testWidgets('screen readers can end it with a double tap', (tester) async {
      final ends = <int>[];
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(EndSlider(onEnd: () => ends.add(1))));
      tester.semantics.tap(find.semantics.byLabel(RegExp('Navigation beenden')));
      expect(ends, hasLength(1));
      handle.dispose();
    });
  });

  group('SpeedSignRow', () {
    late SpeedWatch watch;
    late StateSetter rebuild;

    Future<void> pump(WidgetTester tester, {Size size = const Size(412, 915), bool landscape = false}) {
      watch = _watch(() => rebuild(() {}), () => tester.binding.clock.now());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(_app(
        StatefulBuilder(builder: (_, set) {
          rebuild = set;
          return SpeedSignRow(watch: watch, landscape: landscape);
        }),
        size: size,
      ));
    }

    tearDown(() => watch.dispose());

    for (final (name, size, landscape) in [
      ('portrait', const Size(411, 923), false),
      ('landscape column', const Size(320, 411), true),
      ('small phone', const Size(360, 640), false),
    ]) {
      testWidgets('every sign is large enough and none overlaps ($name)', (tester) async {
        await pump(tester, size: size, landscape: landscape);
        final signs = tempoSigns(watch.roadClass);
        final rects = [
          for (final s in signs) tester.getRect(find.byKey(ValueKey('tempo-sign-$s')))
        ];
        expect(rects, hasLength(5));
        for (var i = 0; i < rects.length; i++) {
          expect(rects[i].width, greaterThanOrEqualTo(56));
          expect(rects[i].height, greaterThanOrEqualTo(landscape ? 56 : 64));
          expect(rects[i].right, lessThanOrEqualTo(size.width));
          if (i > 0) expect(rects[i].left, greaterThanOrEqualTo(rects[i - 1].right - 0.01));
        }
      });
    }

    testWidgets('with a guessed road class 30 and 50 stay, the rest is behind Mehr',
        (tester) async {
      final semantics = tester.ensureSemantics();
      watch = SpeedWatch(
        OverpassService(
            client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        storage: StorageService(),
        now: () => tester.binding.clock.now(),
        onChange: () => rebuild(() {}),
      )..start(RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first);
      await tester.pumpWidget(_app(StatefulBuilder(builder: (_, set) {
        rebuild = set;
        return SpeedSignRow(watch: watch);
      })));
      watch.update(const LatLng(50.001, 10.01), 0, 21); // 76 km/h, no data: guessed
      rebuild(() {});
      await tester.pumpAndSettle();
      expect(watch.roadClassGuessed, isTrue);
      expect(find.byKey(const ValueKey('tempo-sign-30')), findsOneWidget);
      expect(find.byKey(const ValueKey('tempo-sign-50')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tempo-sign-more')));
      await tester.pumpAndSettle();
      expect(find.text('Weitere Tempolimits'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('more-sign-120')));
      await tester.pumpAndSettle();
      expect(watch.own.sign, 120);
      expect(find.text('Weitere Tempolimits'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Mehr Tempolimits. Tempolimit 120, von dir gesetzt')),
          findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a tap sets the own limit, one sign is active, the speed follows', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('tempo-sign-70')));
      await tester.pump();
      expect(watch.own.sign, 70);
      expect(watch.shownLimit, 70);
      expect(find.bySemanticsLabel('Tempolimit 70, von dir gesetzt. Tippen zum Ausschalten.'), findsOneWidget);
      expect(find.bySemanticsLabel('Tempolimit 80 setzen'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('tapping the active sign again switches it off and the sign turns grey',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('tempo-sign-70')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('tempo-sign-70')));
      await tester.pump();
      expect(watch.own.active, isFalse);
      expect(find.bySemanticsLabel('Tempolimit 70 setzen'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a second tap on the same sign within 300 ms is ignored', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('tempo-sign-70')));
      watch.own.clear();
      await tester.tap(find.byKey(const ValueKey('tempo-sign-70')));
      expect(watch.own.active, isFalse);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('tempo-sign-70')));
      expect(watch.own.sign, 70);
    });

    testWidgets('the lifting sign is offered last and gives 100 on the rural road', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('tempo-sign-$liftSign')));
      await tester.pump();
      expect(watch.shownLimit, 100);
      expect(find.bySemanticsLabel('Aufhebung, von dir gesetzt. Tippen zum Ausschalten.'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the row does not change while a finger is on it', (tester) async {
      await pump(tester);
      expect(find.byKey(const ValueKey('tempo-sign-60')), findsOneWidget);
      final finger = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('tempo-sign-80'))));
      // Off every mapped road the route step says "A 8": the row becomes the motorway row.
      watch.update(const LatLng(50.001, 10.01), 0, 10);
      rebuild(() {});
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('tempo-sign-60')), findsOneWidget);
      await finger.up();
      rebuild(() {});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tempo-sign-60')), findsNothing);
      expect(find.byKey(const ValueKey('tempo-sign-130')), findsOneWidget);
    });

    testWidgets('a changed map value makes the sign blink; a tap keeps it', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await pump(tester);
      for (var i = 0; i < 2; i++) {
        watch.update(const LatLng(50.004, 10.0), 0, 10);
      }
      await tester.tap(find.byKey(const ValueKey('tempo-sign-80')));
      for (var i = 0; i < 2; i++) {
        watch.update(const LatLng(50.014, 10.0), 0, 10);
      }
      rebuild(() {});
      await tester.pump();
      expect(watch.own.blinking, isTrue);
      expect(find.bySemanticsLabel(RegExp('Tempolimit 80, prüfen. Die Karte meldet jetzt 70')),
          findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('tempo-sign-80')));
      await tester.pump(const Duration(seconds: 20));
      expect(watch.own.blinking, isFalse);
      expect(watch.own.sign, 80);
      semantics.dispose();
    });
  });

  testWidgets('without signs (on foot) only the slider is at the bottom', (tester) async {
    final route = RoutingService.parseOsrm(osrmNorth(), TravelMode.foot).first;
    await tester.pumpWidget(_app(NavigationBottomBar(
        nav: null, route: route, simulating: false, onStop: () {}, speed: null)));
    expect(find.byType(SpeedSignRow), findsNothing);
    expect(find.byType(EndSlider), findsOneWidget);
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
