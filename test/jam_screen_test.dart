import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_jam.dart';
import 'package:navi/traffic_models.dart';
import 'package:navi/widgets/detour_notice.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/status_strips.dart';
import 'package:navi/widgets/traffic_sheet.dart';
import 'package:navi/widgets/traffic_symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres) => LatLng(50 + metres * _m, 10);
final _line = [_at(0), _at(60000)];
final _route = RouteResult(
  points: _line,
  steps: const [],
  distance: 60000,
  duration: 2160,
  mode: TravelMode.car,
  cumulative: cumulativeDistances(_line),
);

RouteTrafficEvent _event(double from, double to, {TrafficKind kind = TrafficKind.jam, String? cause}) =>
    RouteTrafficEvent(
      event: TrafficEvent(
        id: 'x',
        road: 'A3',
        kind: kind,
        title: '',
        subtitle: 'Köln -> Frankfurt',
        description: '',
        position: _at(from),
        geometry: [_at(from), _at(to)],
        blocked: false,
        future: false,
        delayMinutes: 15,
        cause: cause,
      ),
      alongStart: from,
      alongEnd: to,
      offset: 0,
      blocksRoute: false,
    );

class _Traffic extends TrafficService {
  List<RouteTrafficEvent> events = [];
  DateTime at = DateTime(2026, 12, 24, 17);
  @override
  Future<TrafficReport> reportFor(RouteResult route) async =>
      TrafficReport(roads: const ['A3'], events: events, warningsAt: {'A3': at});
}

void main() {
  late NaviController c;
  late _Traffic traffic;
  late TestVoice voice;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 24, 17);
    traffic = _Traffic();
    voice = TestVoice();
    final off = MockClient((_) async => http.Response('', 503));
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: off),
      router: RoutingService(client: off),
      storage: StorageService(),
      voice: voice,
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: off),
      traffic: traffic,
      now: () => now,
    );
  });

  Future<void> drive(WidgetTester tester, List<RouteTrafficEvent> events) async {
    traffic.events = events;
    c.applyPosition(_at(0));
    c.plan.routes = [_route];
    c.plan.selected = 0;
    c.startNavigation();
    await tester.pump();
  }

  Future<void> show(WidgetTester tester, Widget child, {Size size = const Size(411, 300), double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shots = Platform.environment['NAVI_SHOTS'];
    if (shots != null) {
      await tester.runAsync(() async {
        final dir = '${Platform.environment['HOME']}/.local/share/flutter/bin/cache/artifacts/material_fonts';
        for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
          await (FontLoader(f)..addFont(File('$dir/$n').readAsBytes().then(ByteData.sublistView))).load();
        }
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: shots == null ? null : 'Roboto'),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Align(alignment: Alignment.topCenter, child: child),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    final shots = Platform.environment['NAVI_SHOTS'];
    if (shots == null) return;
    await tester.runAsync(() async {
      final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(
        Offset.zero & tester.view.physicalSize,
      );
      final b = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
    });
  }

  Future<void> end(WidgetTester tester) async {
    c.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  for (final (scale, capsule) in [(1.0, false), (1.8, false), (1.0, true), (1.8, true)]) {
    testWidgets('strip x$scale capsule $capsule: length and lost time, then the time of old data', (tester) async {
      await drive(tester, [_event(12000, 16000)]);
      await show(
        tester,
        StatusStrips(controller: c, onOpen: (_) {}, capsule: capsule),
        size: const Size(360, 600),
        scale: scale,
      );
      expect(find.textContaining(capsule ? '12\u00a0km' : 'Stau, 4\u00a0km lang'), findsOneWidget);
      expect(find.textContaining('+15\u00a0min'), capsule && scale > 1 ? findsNothing : findsOneWidget);
      await shot(tester, 'streifen_${scale}_$capsule');
      now = now.add(const Duration(minutes: 20));
      await show(
        tester,
        StatusStrips(controller: c, onOpen: (_) {}, capsule: capsule),
        size: const Size(360, 600),
        scale: scale,
      );
      expect(find.textContaining('+15'), findsNothing);
      expect(capsule && scale > 1 ? find.byIcon(Icons.history) : find.textContaining('Stand 17:00'), findsOneWidget);
      expect(tester.widgetList<Material>(find.byType(Material)).any((m) => m.color == calmAmber), isTrue);
      await shot(tester, 'streifen_alt_${scale}_$capsule');
      await end(tester);
    });
  }

  testWidgets('a far jam is told at the start and shown for a while; gone, that is said too', (tester) async {
    await drive(tester, [_event(40000, 44000)]);
    await show(tester, DetourNotice(controller: c));
    expect(find.text('Stau, 4\u00a0km lang'), findsOneWidget);
    expect(voice.said, contains(JamTexts.speak('A3', 40000, 4000, 15)));
    await shot(tester, 'meldung_voraus');
    traffic
      ..events = []
      ..at = now.add(const Duration(minutes: 3));
    await c.traffic.load(_route);
    await tester.pump();
    expect(find.text(JamTexts.goneTitle), findsOneWidget);
    expect(voice.said.last, JamTexts.goneSpoken);
    await shot(tester, 'meldung_weg');
    await tester.pump(const Duration(seconds: 13));
    expect(find.text(JamTexts.goneTitle), findsNothing);
    await end(tester);
  });

  testWidgets('a detour can be taken back in the strip, also in big type', (tester) async {
    var undone = 0;
    c.reporter.notice = JamNotice(
      JamNews.detour,
      JamTexts.detourTitle(10),
      JamTexts.detourDetail('A3'),
      undo: () async => undone++,
    );
    await show(tester, DetourNotice(controller: c), size: const Size(360, 600), scale: 1.8);
    await shot(tester, 'meldung_umleitung');
    await tester.tap(find.byKey(const ValueKey('detour-undo')));
    await tester.pump();
    expect(undone, 1);
    expect(find.byKey(const ValueKey('jam-notice')), findsNothing);
    await end(tester);
  });

  testWidgets('road damage is no jam: own symbol, own title', (tester) async {
    await show(
      tester,
      Wrap(
        children: [
          for (final k in TrafficKind.values) ...[
            TrafficSymbol(kind: k, size: 44),
            const SizedBox(width: 8),
            TrafficSymbol(kind: k, size: 28),
            const SizedBox(width: 12),
          ],
        ],
      ),
    );
    await shot(tester, 'zeichen');
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showTrafficSheet(
            context,
            _event(1000, 2000, kind: TrafficKind.hazard, cause: 'Fahrbahnschäden'),
            along: 0,
          ),
          child: const Text('auf'),
        ),
      ),
      size: const Size(411, 700),
    );
    await tester.tap(find.text('auf'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Warnung: Fahrbahnschäden'), findsOneWidget);
    expect(find.text('Stau'), findsNothing);
    await shot(tester, 'blatt_warnung');
    await end(tester);
  });

  test('since when: local time, and the date unless it is today', () {
    final start = DateTime(2026, 9, 9, 14, 43);
    expect(sinceText(start.toUtc(), DateTime(2026, 9, 9, 20)), 'Seit 14:43');
    expect(sinceText(start.toUtc(), DateTime(2026, 12, 24, 20)), 'Seit 9.9., 14:43');
  });
}
