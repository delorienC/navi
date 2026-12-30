import 'package:flutter_test/flutter_test.dart';
import 'package:navi/texts_offline.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/voice_cue.dart';
import 'package:navi/models.dart';
import 'package:navi/widgets/maneuver_icon.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/screen_service.dart';
import 'package:navi/widgets/head_up_view.dart';

class _RecordingScreen implements ScreenService {
  final calls = <String>[];
  @override
  Future<void> enterHeadUp() async => calls.add('enter');
  @override
  Future<void> leaveHeadUp() async => calls.add('leave');
}

NavState _state({bool arrived = false, bool offRoute = false}) => NavState(
  nextStep: RouteStep(
    maneuver: const Maneuver(type: 'turn', modifier: 'right', location: LatLng(0, 0)),
    name: 'Donaudampfschifffahrtsgesellschaftsstraße (B 311)',
    distance: 0,
    duration: 0,
  ),
  stepAfter: null,
  distanceToNext: 300,
  remainingDistance: 12000,
  remainingDuration: 4000,
  snappedPosition: const LatLng(0, 0),
  routeBearing: 0,
  offRoute: offRoute,
  arrived: arrived,
);

void main() {
  late _RecordingScreen screen;
  late int closed;
  setUp(() {
    screen = _RecordingScreen();
    closed = 0;
  });

  Future<void> show(
    WidgetTester tester, {
    NavState? nav,
    bool gpsLost = false,
    bool rerouting = false,
    bool hint = false,
    VoiceCue? seen,
    bool agrees = false,
    int? limit,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HeadUpView(
          nav: nav,
          mode: TravelMode.car,
          speed: 13.9,
          limit: limit,
          seen: seen,
          agrees: agrees,
          gpsLost: gpsLost,
          rerouting: rerouting,
          showHint: hint,
          onHintSeen: () {},
          onClose: () => closed++,
          screen: screen,
        ),
      ),
    );
  }

  double verticalScale(WidgetTester tester) =>
      tester.widget<Transform>(find.byKey(const ValueKey('head-up-content'))).transform.storage[5];

  testWidgets('shows the next turn, mirrored until switched off', (tester) async {
    await show(tester, nav: _state());
    expect(find.text('300 m'), findsOneWidget);
    expect(find.text('50 km/h'), findsOneWidget);
    expect(find.byIcon(Icons.turn_right), findsOneWidget);
    expect(verticalScale(tester), -1);

    await tester.tap(find.byTooltip('Normal anzeigen'));
    await tester.pump();
    expect(verticalScale(tester), 1);
    expect(find.byTooltip('Spiegeln'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('says why there is no guidance', (tester) async {
    await show(tester);
    expect(find.text('Warte auf GPS …'), findsOneWidget);
    await show(tester, nav: _state(), gpsLost: true);
    expect(find.text('Kein GPS'), findsOneWidget);
    expect(find.text('300 m'), findsNothing);
    await show(tester, nav: _state(offRoute: true));
    expect(find.text(OfflineTexts.rerouting), findsOneWidget);
    await show(tester, nav: _state(arrived: true), gpsLost: true);
    expect(find.text('Ziel erreicht'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('closes by button and by back gesture, and restores the screen', (tester) async {
    await show(tester, nav: _state());
    expect(screen.calls, ['enter']);
    await tester.tap(find.byTooltip('Schließen'));
    await tester.binding.handlePopRoute();
    expect(closed, 2);
    await tester.pumpWidget(const SizedBox());
    expect(screen.calls.last, 'leave');
  });

  testWidgets('dims the buttons after five seconds until touched', (tester) async {
    double opacity() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first).opacity;
    await show(tester, nav: _state());
    await tester.pump(const Duration(seconds: 6));
    expect(opacity(), 0.3);
    await tester.tapAt(const Offset(400, 200));
    await tester.pump();
    expect(opacity(), 1);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(360, 640), Size(412, 915), Size(740, 360)]) {
    testWidgets('fits on a screen of $size, also with large system text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await show(tester, nav: _state(), hint: true);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final size in const [Size(360, 640), Size(915, 412), Size(760, 360)]) {
    testWidgets('a sign the camera put in stands beside the arrow $size, a tick beside the limit', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await show(tester, nav: _state(), limit: 70);
      final speed = tester.getRect(find.text('50 km/h'));
      await show(
        tester,
        nav: _state(),
        limit: 70,
        agrees: true,
        seen: const VoiceCue(1, CueKind.sign, null, SignKind.stop, true),
      );
      expect(tester.takeException(), isNull);
      final sign = tester.getRect(find.byKey(const ValueKey('head-up-seen')));
      expect(sign.width, greaterThanOrEqualTo(90));
      for (final other in [find.byType(ManeuverIcon), find.byType(SpeedLimitSign), find.text('50 km/h')]) {
        expect(tester.getRect(other).overlaps(sign), isFalse, reason: '$other');
      }
      expect(tester.getRect(find.text('50 km/h')).height, closeTo(speed.height, 1), reason: 'the speed stays as large');
      expect(find.byKey(const ValueKey('head-up-agrees')), findsOneWidget);
    });
  }
}
