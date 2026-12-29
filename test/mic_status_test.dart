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
import 'package:navi/services/speech_listener.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_mic.dart';
import 'package:navi/texts_screen.dart';
import 'package:navi/widgets/mic_banner.dart';
import 'package:navi/widgets/mic_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late FakeSpeech speech;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = FakeSpeech();
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: TestVoice(),
      speech: speech,
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Widget app() => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Column(
          children: [
            MicStatus(mic: c.mic),
            MicPills(mic: c.mic),
            MicBanner(mic: c.mic),
            TextButton(
              key: const ValueKey('switch'),
              onPressed: () => toggleMic(context, c),
              child: const Text('switch'),
            ),
          ],
        ),
      ),
    ),
  );

  testWidgets('nothing shows while the microphone is off', (tester) async {
    await tester.pumpWidget(app());
    expect(find.byKey(const ValueKey('mic-indicator')), findsNothing);
  });

  testWidgets('shows a headset exactly while the headset is the microphone', (tester) async {
    await tester.runAsync(c.mic.enable);
    await tester.pumpWidget(app());
    expect(find.byIcon(Icons.mic), findsOneWidget);
    speech.headset.value = true;
    await tester.pump();
    expect(find.byIcon(Icons.headset_mic), findsOneWidget);
    expect(find.bySemanticsLabel(ScreenTexts.headsetListens), findsOneWidget);
    speech.headset.value = false;
    await tester.pump();
    expect(find.byIcon(Icons.mic), findsOneWidget);
    speech.headset.value = true;
    speech.fail();
    await tester.pump();
    expect(find.byIcon(Icons.mic_off), findsWidgets, reason: 'a problem goes first');
    expect(find.byIcon(Icons.headset_mic), findsNothing);
  });

  testWidgets('on: a round indicator of 40 dp, then the pill after a command', (tester) async {
    await tester.runAsync(() async {
      c.applyPosition(const LatLng(50, 10));
      await c.mic.enable();
    });
    await tester.pumpWidget(app());
    expect(tester.getSize(find.byKey(const ValueKey('mic-indicator'))), const Size(40, 40));
    expect(find.byKey(const ValueKey('mic-pill')), findsNothing);
    await tester.runAsync(() async {
      speech.say('Tempolimit 50');
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    expect(find.text('Verstanden: Tempolimit 50'), findsOneWidget);
  });

  testWidgets('a problem shows a red pill that a tap dismisses', (tester) async {
    speech.result = ListenStart.unavailable;
    await tester.runAsync(() => c.mic.enable());
    await tester.pumpWidget(app());
    expect(find.text(MicTexts.unavailable), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mic-pill')));
    await tester.pump();
    expect(find.byKey(const ValueKey('mic-pill')), findsNothing);
  });

  testWidgets('without permission the reason is shown first; "Nicht jetzt" keeps it off', (tester) async {
    speech.permitted = false;
    await tester.pumpWidget(app());
    await tester.tap(find.byKey(const ValueKey('switch')));
    await tester.pumpAndSettle();
    expect(find.text(MicTexts.permissionBody), findsOneWidget);
    // Says where the speech is recognised.
    expect(MicTexts.permissionBody, contains('Dein Handy erkennt, was du sagst'));
    await tester.tap(find.text(MicTexts.permissionNo));
    await tester.pumpAndSettle();
    expect(c.mic.on, isFalse);
    expect(speech.listening, isFalse);
  });

  testWidgets('"Erlauben" switches it on, the next tap switches it off', (tester) async {
    speech.permitted = false;
    await tester.pumpWidget(app());
    await tester.tap(find.byKey(const ValueKey('switch')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text(MicTexts.permissionYes));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(c.mic.on, isTrue);
    speech.permitted = true;
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('switch')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(c.mic.on, isFalse);
  });

  testWidgets('long banners wrap inside the screen at 360 dp and text 1.3, "2 km" stays together', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: 12,
                top: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 56, height: 56),
                    SizedBox(width: 280, child: MicBanner(mic: c.mic)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await c.mic.enable();
    await tester.pump();
    for (final say in ['Baustelle in 2 Kilometern', 'Tempo 70']) {
      speech.say(say);
      await tester.pump(const Duration(milliseconds: 50));
    }
    c.mic.replacedNotice(70);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('mic-pill')), findsOneWidget);
    expect(tester.getTopRight(find.byKey(const ValueKey('mic-pill'))).dx, lessThanOrEqualTo(360 - 12 + 0.5));
    await tester.pump(const Duration(seconds: 4));
  });
}
