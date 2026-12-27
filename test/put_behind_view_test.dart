import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/auto_close.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/widgets/free_drive_overlay.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/time_board.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late FakeSpeech speech;
  late AutoClose menu;
  var now = DateTime(2026, 12, 22, 10);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'sign_game': jsonEncode({'on': true, 'signs': []}),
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
      now: () => now,
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() {
    menu.dispose();
    c.dispose();
  });

  var at = 0.0;
  void drive(double metres) {
    at += metres;
    now = now.add(const Duration(seconds: 1));
    c.applyPosition(LatLng(50 + at * _metre, 10), speed: 14, accuracy: 5, heading: 0);
  }

  Future<void> show(WidgetTester tester, Size size, String words) async {
    at = 0;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await c.game.load();
    for (var i = 0; i < 20; i++) {
      drive(14);
    }
    await c.mic.enable();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: Listenable.merge([c, c.game]),
            builder: (_, _) =>
                FreeDriveOverlay(controller: c, landscape: size.width > size.height, menu: menu, onSearch: () {}),
          ),
        ),
      ),
    );
    speech.say(words);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder inList(Type type) => find.descendant(of: find.byType(SignColumn), matching: find.byType(type));

  for (final size in [const Size(412, 915), const Size(760, 360)]) {
    testWidgets('$size: a sign said with minus stands in the list with its way behind', (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester, size, 'Ampel minus 150 Meter');
      expect(tester.widget<SignIcon>(inList(SignIcon)).kind, SignKind.trafficLightHere);
      // The way behind as it is now, in steps of 10 m.
      int shown() => (c.mic.placed!.behind(c.me!) / 10).round() * 10;
      final first = shown();
      expect(first, inInclusiveRange(120, 160));
      expect(find.text('$first m hinter dir'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Ampel, $first Meter hinter dir')), findsOneWidget);
      // The board begins at the left edge of the sign and stays on the screen.
      final board = tester.getRect(find.byType(BehindBoard));
      final sign = tester.getRect(inList(SignIcon));
      final box = tester.getRect(find.descendant(of: find.byType(BehindBoard), matching: find.byType(Container)));
      size.width > size.height
          ? expect(box.left, closeTo(sign.left, 0.5))
          : expect(box.right, closeTo(sign.right, 0.5));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(size.width));
      expect(box.top, greaterThanOrEqualTo(sign.bottom));
      expect(board.height, 22);
      // It grows while the car drives on, and goes after 8 seconds.
      drive(32);
      await tester.pump();
      expect(shown(), greaterThanOrEqualTo(first + 30));
      expect(find.text('${shown()} m hinter dir'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(BehindBoard), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      handle.dispose();
    });

    testWidgets('$size: a limit said with minus says below itself where it lies', (tester) async {
      await show(tester, size, 'Tempo 80 minus 50 Meter');
      expect(inList(BehindBoard), findsOneWidget);
      expect(find.textContaining('m hinter dir'), findsWidgets);
      expect(
        tester.getRect(find.byType(BehindBoard)).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(SpeedLimitSign).first).bottom),
      );
      await tester.pump(const Duration(seconds: 9));
      expect(find.byType(BehindBoard), findsNothing);
      expect(find.byType(MapLimitSign), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('the lights themselves look unlike the warning of them', (tester) async {
    Future<void> show(SignKind kind) => tester.pumpWidget(
      MaterialApp(
        home: Center(child: SignIcon(kind: kind, size: 100)),
      ),
    );
    await show(SignKind.trafficLight);
    final warning = find.descendant(of: find.byType(SignIcon), matching: find.byType(CustomPaint));
    expect(warning, paints..path());
    await show(SignKind.trafficLightHere);
    expect(warning, isNot(paints..path()));
    expect(
      warning,
      paints
        ..rrect(rrect: RRect.fromLTRBR(25, 0, 75, 100, const Radius.circular(14)))
        ..rrect()
        ..circle(y: 20)
        ..circle(y: 50)
        ..circle(y: 80),
    );
  });
}
