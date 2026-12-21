import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/models.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:navi/widgets/landscape_banner.dart';
import 'package:navi/widgets/navigation_overlay.dart';
import 'package:navi/widgets/speedometer.dart';

import 'support/harness.dart';

const _long = 'An der Gabelung rechts halten und danach der Beschilderung Richtung Frankfurt folgen';

NavState _state(String name, {double distance = 300}) => NavState(
      nextStep: RouteStep(
          maneuver: const Maneuver(type: 'turn', modifier: 'right', location: LatLng(50, 10)),
          name: name,
          distance: 100,
          duration: 10,
          alongRoute: 100),
      stepAfter: null,
      distanceToNext: distance,
      remainingDistance: 5000,
      remainingDuration: 600,
      snappedPosition: const LatLng(50, 10),
      routeBearing: 0,
      offRoute: false,
      arrived: false,
    );

final _ruralRoad = {
  'type': 'way',
  'id': 7,
  'tags': {'highway': 'primary', 'maxspeed': '100'},
  'geometry': [
    for (var i = 0; i <= 20; i++) {'lat': 50 + i * 0.001, 'lon': 10.0}
  ],
};

Rect _rect(WidgetTester tester, Finder f) => tester.getRect(f.first);

Future<void> _start(WidgetTester tester, Future<void> Function() settle, FakeGeolocator gps) async {
  gps.positions.add(fix(50, 10));
  await settle();
  tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
      const TapPosition(Offset.zero, Offset.zero), const LatLng(50.01, 10));
  await settle();
  await tester.ensureVisible(find.text('Starten'));
  await tester.tap(find.text('Starten'));
  await settle();
}

void main() {
  group('instruction size', () {
    test('a long instruction shrinks but stays whole down to 16 sp in 4 lines', () {
      final size = instructionSize(_long, 215, 125);
      expect(size, inInclusiveRange(16, 22));
      expect(instructionSize('Rechts', 215, 125), 22);
    });

    test('a text that does not fit even at 16 sp keeps 16 sp', () {
      expect(instructionSize('Wort ' * 80, 215, 125), 16);
    });
  });

  for (final (width, height) in [(568.0, 320.0), (640.0, 320.0)]) {
    testWidgets('the banner shows the whole long instruction at ${width}x$height', (tester) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      final column = bannerColumnWidth(width);
      final rest = height - 8 - 4 - 142 - 8;
      await tester.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: column - 20,
            child: LandscapeBanner(
                nav: _state('Frankfurt'),
                mode: TravelMode.car,
                maxHeight: rest),
          ),
        ),
      ));
      final text = find.byKey(const ValueKey('landscape-instruction'));
      final banner = tester.getRect(find.byType(LandscapeBanner));
      expect(banner.height, lessThanOrEqualTo(rest));
      expect(tester.getRect(text).bottom, lessThanOrEqualTo(banner.bottom));
      final render = tester.renderObject<RenderParagraph>(text);
      expect(render.didExceedMaxLines, isFalse);
      expect(find.bySemanticsLabel(RegExp('Frankfurt')), findsOneWidget);
      handle.dispose();
    });
  }

  testWidgets('an instruction too long even for 16 sp is cut but read out whole', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 280,
          child: LandscapeBanner(
              nav: _state('der Beschilderung Richtung Frankfurt am Main und weiter nach '
                  'Darmstadt, Mannheim, Karlsruhe, Basel und Zürich folgen'),
              mode: TravelMode.car,
              maxHeight: 158),
        ),
      ),
    ));
    final text = find.byKey(const ValueKey('landscape-instruction'));
    expect(tester.widget<Text>(text).style!.fontSize, 16);
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isTrue);
    expect(find.bySemanticsLabel(RegExp('Zürich folgen')), findsOneWidget);
    handle.dispose();
  });

  for (final (width, height, padding) in [
    (568.0, 320.0, FakeViewPadding.zero),
    (640.0, 320.0, FakeViewPadding.zero),
    (667.0, 375.0, FakeViewPadding.zero),
    (844.0, 390.0, FakeViewPadding(left: 47, right: 47, bottom: 21)),
    (915.0, 412.0, FakeViewPadding.zero),
  ]) {
    testWidgets('landscape ${width}x$height: all fixed, fingers fit, warning beside the column',
        (tester) async {
      final servers = FakeServers()
        ..overpassWays = [_ruralRoad]
        ..autobahn['A8/closure'] = closureAnswer();
      await runNavi(tester, Size(width, height), servers, (gps, settle) async {
        await _start(tester, settle, gps);
        tester.view.padding = padding;
        tester.view.viewPadding = padding;
        addTearDown(tester.view.resetPadding);
        gps.positions.add(fix(50.0005, 10, speed: 25));
        gps.positions.add(fix(50.0006, 10, speed: 25));
        await settle();
        final screen = Offset.zero & Size(width, height);
        final column = bannerColumnWidth(width, padding.left);
        expect(column, lessThanOrEqualTo(width * 0.55));

        final end = _rect(tester, find.byType(EndButton));
        expect(end.size, const Size(64, 64));
        expect(screen.contains(end.bottomRight), isTrue);
        expect(end.bottom, lessThanOrEqualTo(height - padding.bottom));
        expect(end.left, greaterThanOrEqualTo(column));
        expect(end.right, lessThanOrEqualTo(width - padding.right));

        // Column from top to bottom: banner, speedometer, action bar.
        final banner = _rect(tester, find.byType(LandscapeBanner));
        final tacho = _rect(tester, find.byType(Speedometer));
        final bar = _rect(tester, find.byType(DriveActionBar));
        expect(bar.height, 64);
        expect(bar.bottom, lessThanOrEqualTo(height - padding.bottom + 0.01));
        expect(bar.right, lessThanOrEqualTo(column));
        expect(tacho.top, greaterThanOrEqualTo(banner.bottom));
        expect(tacho.bottom, lessThanOrEqualTo(bar.top));
        expect(tacho.right, lessThanOrEqualTo(column));
        expect(find.byType(SingleChildScrollView), findsNothing);

        final notice = _rect(tester, find.textContaining('© OpenStreetMap'));
        expect(notice.overlaps(end), isFalse, reason: 'notice under the end button');
        expect(notice.left, greaterThanOrEqualTo(column));
        expect(notice.bottom, lessThanOrEqualTo(height));

        final menu = _rect(tester, find.byKey(const ValueKey('map-menu-toggle')));
        expect(menu.size, const Size(56, 56));
        expect(menu.left, greaterThanOrEqualTo(column));

        final capsule = _rect(tester, find.text('Sperrung auf deiner Route'));
        expect(capsule.left, greaterThanOrEqualTo(column));
        expect(capsule.overlaps(banner), isFalse);
        expect(capsule.overlaps(menu), isFalse);
        expect(capsule.overlaps(tacho), isFalse);
        expect(capsule.overlaps(end), isFalse);
        await endNavigation(tester, settle);
      });
    });
  }
}
