import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/mic_banner.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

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
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Future<void> drive() async {
    c.applyPosition(_start);
    await c.selectPlace(_goal);
    c.startNavigation();
    c.applyPosition(const LatLng(50.001, 10.0), speed: 14, accuracy: 5, heading: 0);
    expect(await c.mic.enable(), MicResult.on);
  }

  Future<void> say(String s) async {
    speech.say(s);
    await Future<void>.delayed(Duration.zero);
  }

  /// Writes a picture for a look by eye, only when NAVI_SHOTS names a folder.
  Future<void> shot(WidgetTester tester, String name) async {
    final folder = Platform.environment['NAVI_SHOTS'];
    if (folder == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Widget column(Size size, {double scale = 1}) => MediaQuery(
    data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
    child: MaterialApp(
      home: Scaffold(
        backgroundColor: const Color(0xFFE8EAED),
        body: RepaintBoundary(
          key: const ValueKey('shot'),
          child: Align(
            alignment: Alignment.topLeft,
            child: SignColumn(controller: c, limit: const MapLimitSign(limit: 50, size: 56), slots: 2, size: 56),
          ),
        ),
      ),
    ),
  );

  Finder inText() => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('in '));
  int shownMeters(WidgetTester tester) =>
      int.parse(RegExp(r'\d+').firstMatch(tester.widget<Text>(inText()).data!)![0]!);

  Future<void> driveTo(double meters) async {
    var lat = c.me!.latitude;
    final to = lat + meters / 111195;
    do {
      lat = (lat + 0.0002).clamp(0, to);
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(LatLng(lat, 10.0), speed: 14, accuracy: 5, heading: 0, time: now);
    } while (lat < to);
  }

  for (final (name, size) in [('hoch', const Size(360, 760)), ('quer', const Size(760, 360))]) {
    testWidgets('$name: a limit said ahead stands first under the limit, counting down, also with the game off', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await drive();
        await say('Tempo 50');
        await say('Tempo 70 in 300 Meter');
        await driveTo(0.1);
      });
      await tester.pumpWidget(column(size));
      expect(find.byType(SpeedLimitSign), findsNWidgets(2), reason: 'the limit in force and the one ahead');
      expect(shownMeters(tester), closeTo(300, 10));
      await shot(tester, 'limit_voraus_$name');
      await tester.runAsync(() => driveTo(100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(shownMeters(tester), closeTo(200, 30));
    });
  }

  testWidgets('amber when too fast to come to the sign', (tester) async {
    await tester.runAsync(() async {
      await drive();
      await say('Tempo 50');
      await say('Tempo 30 in 300 Meter');
      c.applyPosition(LatLng(c.me!.latitude + 5 / 111195, 10.0), speed: 30, accuracy: 5, heading: 0, time: now);
    });
    await tester.pumpWidget(column(const Size(360, 760)));
    final box = tester.widget<DecoratedBox>(find.ancestor(of: inText(), matching: find.byType(DecoratedBox)).first);
    expect((box.decoration as BoxDecoration).color, warnAmber);
    await shot(tester, 'limit_voraus_amber');
  });

  testWidgets('a limit of the driver, also a higher one, shows without any said announcement', (tester) async {
    await tester.runAsync(() async {
      await drive();
      await say('Tempo 50');
      // 300 m on: a higher limit begins there; saved as the driver's own for the way
      await say('Tempo 70 in 300 Meter');
      await driveTo(0.1);
    });
    expect(c.ahead.listed?.kmh, 70, reason: 'higher than the limit in force');
  });

  for (final (name, size) in [('hoch', const Size(360, 760)), ('quer', const Size(760, 360))]) {
    testWidgets('$name: "Nicht verstanden" is a grey amber pill with what was heard, not green or red', (tester) async {
      await tester.runAsync(() async {
        await drive();
        await say('Baustelle blubb');
      });
      expect(c.mic.bannerUnclear, isTrue);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.3)),
          child: MaterialApp(
            home: Scaffold(
              body: RepaintBoundary(
                key: const ValueKey('shot'),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: MicBanner(mic: c.mic),
                ),
              ),
            ),
          ),
        ),
      );
      final pill = tester.widget<Container>(find.byKey(const ValueKey('mic-pill')));
      expect((pill.decoration as BoxDecoration).color, unclearAmber);
      expect(find.textContaining('Baustelle blubb'), findsOneWidget);
      await shot(tester, 'nicht_verstanden_$name');
      await tester.runAsync(() => say('Stau'));
      expect(c.mic.bannerUnclear, isFalse);
    });
  }

  for (final b in Brightness.values) {
    for (final (name, size) in [('hoch', const Size(360, 760)), ('quer', const Size(760, 360))]) {
      testWidgets('whole page $name $b: limit, limit ahead, one more sign, and the pill under the banner', (
        tester,
      ) async {
        await tester.runAsync(() async {
          await drive();
          await c.game.setOn(true);
          await say('Tempo 50');
          await say('Ampel voraus');
          await say('Tempo 70 in 300 Meter');
          await say('Baustelle blubb');
          await driveTo(0.1);
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.3)),
            child: MaterialApp(
              theme: ThemeData(brightness: b),
              home: Scaffold(
                body: RepaintBoundary(
                  key: const ValueKey('shot'),
                  child: Stack(
                    children: [
                      Positioned(left: 12, top: 8, width: 336, child: MicBanner(mic: c.mic)),
                      Positioned(
                        right: 12,
                        top: size.height > size.width ? 150 : 8,
                        child: SignColumn(
                          controller: c,
                          limit: const MapLimitSign(limit: 50, size: 56),
                          slots: 2,
                          size: 56,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(SpeedLimitSign), findsNWidgets(2));
        expect(find.byType(SignIcon), findsOneWidget);
        // same width and the same 4 dp gap above every sign as the other signs of the list
        final column = tester.getRect(find.byType(SignColumn));
        expect(column.width, 72);
        final ahead = tester.getRect(find.byType(SpeedLimitSign).last);
        final other = tester.getRect(find.byType(SignIcon));
        expect(ahead.width, other.width);
        // the row: the sign whole, 4 dp, then the distance; nothing overlaps
        final box = tester.getRect(
          find
              .ancestor(
                of: find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('in ')),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        expect(box.top - ahead.bottom, 4);
        expect(ahead.height, 56);
        final next = tester.getRect(find.byType(SignIcon));
        expect(next.top, greaterThanOrEqualTo(box.bottom), reason: 'the next sign starts below the distance');
        await shot(tester, 'seite_${name}_${b.name}');
      });
    }
  }
}
