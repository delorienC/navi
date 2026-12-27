import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/auto_close.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/speech_listener.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_mic.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:navi/widgets/junction_symbol.dart';
import 'package:navi/widgets/navigation_overlay.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/free_drive_overlay.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_glow.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

/// Sentences whose confirmations are the longest the microphone shows.
const _sentences = [
  'Baustelle in 2 Kilometern',
  'Tempo 80 Uhrzeit 6 bis 22',
  'Tempo 130 Uhrzeit 22 Uhr 30 bis 6 Uhr 30',
  'Schild Verkehrsberuhigter Bereich Ende',
  'Schild Überholverbot Lkw Ende',
  'Schild Ampel, Vorfahrtsstraße minus 500 Meter',
  'Korrektur Schild Verkehrsberuhigter Bereich löschen',
  'Tempo 100 minus 500 Meter',
  'zurück',
];

final _countryRoad = {
  'type': 'way',
  'id': 1,
  'tags': {'highway': 'primary', 'maxspeed': '100'},
  'geometry': [
    for (var i = 0; i <= 20; i++) {'lat': 50.0 + 0.001 * i, 'lon': 10.0},
  ],
};

/// The font of the phone: the square test font would double every line.
Future<void> _loadRoboto() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final file in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    loader.addFont(Future.value(ByteData.view(File('$dir/$file').readAsBytesSync().buffer)));
  }
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadRoboto);
  late NaviController c;
  late FakeSpeech speech;
  late AutoClose menu;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'sign_game': jsonEncode({
        'version': 2,
        'on': true,
        'signs': [
          const RoadSign(id: 1, kind: SignKind.stop, at: LatLng(50.0032, 10), bearing: 0).encode(),
          const RoadSign(id: 2, kind: SignKind.priority, at: LatLng(50.0027, 10), bearing: 0).encode(),
        ],
      }),
    });
    speech = FakeSpeech();
    menu = AutoClose();
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: TestVoice(),
      speech: speech,
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [_countryRoad],
          }),
        ),
        wait: (_) async {},
      ),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() {
    menu.dispose();
    c.dispose();
  });

  Future<void> show(WidgetTester tester, Size size, double scale) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    c.applyPosition(const LatLng(50, 10));
    await c.game.load();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) =>
                FreeDriveOverlay(controller: c, landscape: size.width > size.height, menu: menu, onSearch: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Every pill is whole, on the screen and beside everything else.
  void expectReadable(WidgetTester tester, Size size, String why, {bool atTop = true}) {
    final pill = find.byKey(const ValueKey('mic-pill'));
    expect(pill, findsOneWidget, reason: why);
    final text = find.descendant(of: pill, matching: find.byType(Text));
    expect(tester.widget<Text>(text).maxLines, isNull, reason: why);
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse, reason: why);
    final box = tester.getRect(pill);
    if (atTop) {
      final turn = find.byType(ManeuverBanner);
      final wide = size.width > size.height;
      final edge = turn.evaluate().isEmpty || wide ? 0.0 : tester.getBottomLeft(turn).dy;
      final strips = find.byType(JunctionSymbol).evaluate().isEmpty || wide ? 0.0 : 60.0;
      expect(box.top - edge - strips, lessThanOrEqualTo(24), reason: '$why: at the top, not under the microphone');
    }
    expect(box.left >= 0 && box.top >= 0, isTrue, reason: '$why at $box');
    expect(box.right <= size.width && box.bottom <= size.height, isTrue, reason: '$why at $box');
    for (final other in [
      find.byType(SignColumn),
      find.byKey(const ValueKey('map-menu-toggle')),
      find.byTooltip('Freie Fahrt beenden'),
      find.byType(EndButton),
      find.byType(ManeuverBanner),
      find.byType(JunctionSymbol),
      find.byType(Speedometer),
      if (!atTop) find.byKey(const ValueKey('mic-indicator')),
    ]) {
      if (other.evaluate().isEmpty) continue;
      expect(box.overlaps(tester.getRect(other)), isFalse, reason: '$why $box covers $other ${tester.getRect(other)}');
    }
  }

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 1.3),
    (const Size(412, 915), 1.3),
    (const Size(760, 360), 1.3),
    (const Size(640, 360), 1.0),
  ]) {
    testWidgets('$size x$scale: the long confirmations are readable and cover nothing', (tester) async {
      await c.mic.enable();
      await show(tester, size, scale);
      for (final sentence in _sentences) {
        speech.say(sentence);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        expectReadable(tester, size, sentence);
        await tester.pump(VoiceControl.placedFor); // the banner and the board go
      }
    });

    testWidgets('$size x$scale: the reasons in red are readable too', (tester) async {
      await show(tester, size, scale);
      for (final (result, reason) in [
        (ListenStart.denied, MicTexts.deniedBanner),
        (ListenStart.unavailable, MicTexts.unavailable),
      ]) {
        speech.result = result;
        await c.mic.enable();
        await tester.pump();
        expect(find.text(reason), findsOneWidget);
        expectReadable(tester, size, '$result', atTop: false);
        c.mic.dismissProblem();
        await tester.pump();
      }
    });
  }

  for (final (size, scale) in [(const Size(360, 640), 1.3), (const Size(412, 915), 1.0), (const Size(760, 360), 1.3)]) {
    testWidgets('navigation $size x$scale: with the junction strip, messages cover nothing', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await c.game.load();
      await tester.runAsync(() async {
        await c.mic.enable();
        c.applyPosition(const LatLng(50, 10));
        await c.selectPlace(const Place(name: 'Ziel', subtitle: '', location: LatLng(50.01, 10)));
        c.startNavigation();
        for (final lat in [50.0005, 50.001, 50.0015, 50.002]) {
          c.applyPosition(LatLng(lat, 10), speed: 22, accuracy: 5, heading: 0);
          await Future<void>.delayed(Duration.zero);
        }
      });
      expect(c.ahead.junctionHint, isNotNull);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: c,
              builder: (_, _) => NavigationOverlay(
                controller: c,
                landscape: size.width > size.height,
                panelHeight: 60,
                onPanelHeight: (_) {},
                onOverview: () {},
                onTraffic: (_) {},
                menu: menu,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(JunctionSymbol).evaluate().length + find.byType(SignGlow).evaluate().length, 1);
      for (final sentence in _sentences) {
        speech.say(sentence);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        expectReadable(tester, size, sentence);
        await tester.pump(VoiceControl.placedFor); // the banner and the board go
      }
    });
  }
}
