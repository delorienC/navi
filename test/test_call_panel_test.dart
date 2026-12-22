import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/screens/voice_commands_screen.dart';
import 'package:navi/texts_test_call.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late FakeSpeech speech;
  late TestVoice voice;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = FakeSpeech();
    voice = TestVoice();
    now = DateTime(2026, 12, 21, 10);
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: voice,
      speech: speech,
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(
          client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Widget page(Brightness b) => MaterialApp(
        theme: ThemeData(brightness: b),
        builder: (ctx, w) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(textScaler: const TextScaler.linear(1.3)), child: w!),
        home: VoiceCommandsScreen(mic: c.mic),
      );

  for (final b in Brightness.values) {
    for (final size in const [Size(360, 760), Size(760, 360)]) {
      testWidgets('test panel: all three states fit, $b $size, text 1.3', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(page(b));
        expect(find.text(TestCallTexts.button), findsOneWidget);

        c.mic.testRun.begin(() {});
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(TestCallTexts.waiting), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

        c.mic.testRun.finish(positive: true);
        await tester.pump();
        expect(find.text(TestCallTexts.positive), findsWidgets);
        expect(find.byIcon(Icons.check_circle), findsOneWidget);

        c.mic.testRun.finish(positive: false);
        await tester.pump();
        expect(find.text(TestCallTexts.negative), findsWidgets);
        expect(find.text(TestCallTexts.negativeTip), findsOneWidget);
        expect(find.byIcon(Icons.cancel), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
        expect(tester.takeException(), isNull);

        c.mic.testRun.clear();
        await tester.pump();
        expect(find.text(TestCallTexts.negative), findsNothing);
      });
    }
  }

  testWidgets('without a microphone the page has no test button', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: VoiceCommandsScreen()));
    expect(find.text(TestCallTexts.button), findsNothing);
  });
}
