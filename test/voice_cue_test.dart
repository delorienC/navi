import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/voice_cue_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  // The limit's place in the list: its sign is centred at (60, 694).
  Widget app({double leftInset = 0, Key place = limitSlotKey, double listOpacity = 1}) => Builder(
    builder: (_) => MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned(
              left: 20,
              top: 670,
              width: 80,
              height: 60,
              child: AnimatedOpacity(
                opacity: listOpacity,
                duration: Duration.zero,
                child: Container(key: place, color: Colors.blue),
              ),
            ),
            Positioned.fill(
              child: VoiceCueOverlay(mic: c.mic, leftInset: leftInset),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> say(WidgetTester tester, String s) async {
    await tester.runAsync(() => c.mic.handle(s));
    await tester.pump();
  }

  Future<void> start(WidgetTester tester, Widget w) async {
    if (tester.view.physicalSize.width != 800) {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
    }
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    c.applyPosition(const LatLng(50, 10));
    await tester.runAsync(() => c.mic.enable());
    await tester.pumpWidget(w);
  }

  Finder sign() => find.byType(SpeedLimitSign);

  testWidgets('a limit shows in the middle, stands, flies to its place in the list, goes', (tester) async {
    await start(tester, app());
    expect(sign(), findsNothing);
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getCenter(sign()), const Offset(180, 380));
    expect(tester.getSize(sign()).width, 288 - 6, reason: 'three times the former 96');
    await tester.pump(const Duration(milliseconds: 540));
    expect(tester.getCenter(sign()), const Offset(180, 380));
    await tester.pump(const Duration(milliseconds: 300));
    expect((tester.getCenter(sign()) - const Offset(60, 694)).distance, lessThan(40));
    await tester.pump(const Duration(milliseconds: 200));
    expect(sign(), findsNothing);
  });

  testWidgets('what the camera saw shows no sign, also with the microphone on; the next words do', (tester) async {
    await start(tester, app());
    await tester.runAsync(() => c.mic.enterSeen((kmh: 80, sign: null)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(c.mic.bannerSeen, isTrue);
    expect(sign(), findsNothing);
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 200));
    expect(sign(), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('undo and unknown sentences show nothing', (tester) async {
    await start(tester, app());
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(seconds: 3));
    await say(tester, 'Rückgängig');
    await say(tester, 'Hallo Welt');
    await tester.pump(const Duration(milliseconds: 100));
    expect(sign(), findsNothing);
  });

  testWidgets('a new command replaces the sign; only one at a time', (tester) async {
    await start(tester, app());
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 500));
    await say(tester, 'Tempolimit 70');
    await tester.pump(const Duration(milliseconds: 250));
    expect(sign(), findsOneWidget);
  });

  testWidgets('reduced motion: fades in the middle, never moves', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    await start(tester, app());
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.getCenter(sign()), const Offset(180, 380));
    await tester.pump(const Duration(milliseconds: 150));
    expect(sign(), findsNothing);
  });

  testWidgets('landscape: the middle of the map right of the left panel', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    await start(tester, app(leftInset: 300));
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getCenter(sign()), const Offset(550, 180));
    expect(tester.getSize(sign()).width, 288 - 6);
  });

  testWidgets('a small map: never more than 85 % of its shorter side', (tester) async {
    tester.view.physicalSize = const Size(800, 300);
    tester.view.devicePixelRatio = 1;
    await start(tester, app(leftInset: 300));
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getSize(sign()).width, closeTo(300 * 0.85 - 6, 0.1));
  });

  testWidgets('the map is free again after 1.1 seconds', (tester) async {
    await start(tester, app());
    await say(tester, 'Tempolimit 50');
    await tester.pump(const Duration(milliseconds: 1000));
    expect(sign(), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 110));
    expect(sign(), findsNothing);
  });

  testWidgets('a missing place: the sign fades in place, no crash', (tester) async {
    await start(tester, app());
    await say(tester, 'Stau');
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  Future<Offset> midFlight(WidgetTester tester, Widget w, String words) async {
    await start(tester, w);
    await say(tester, words);
    await tester.pump(const Duration(milliseconds: 740));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 280));
    final at = tester.getCenter(
      find.descendant(of: find.byType(VoiceCueOverlay), matching: find.byType(Transform)).first,
    );
    await tester.pump(const Duration(seconds: 1));
    return at;
  }

  testWidgets('Stau flies to the first free place of the list, not to a button', (tester) async {
    final at = await midFlight(tester, app(place: freeSlotKey), 'Stau');
    expect((at - const Offset(60, 698)).distance, lessThan(15));
  });

  testWidgets('large text: the sign still flies to the list', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    final at = await midFlight(tester, app(), 'Tempolimit 50');
    expect((at - const Offset(60, 694)).distance, lessThan(15));
  });

  testWidgets('a hidden list is no target: the sign goes in the middle', (tester) async {
    final at = await midFlight(tester, app(listOpacity: 0), 'Tempolimit 50');
    expect(at, const Offset(180, 380));
  });
}
