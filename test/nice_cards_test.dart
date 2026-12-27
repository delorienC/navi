import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/moon.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_scenic.dart';
import 'package:navi/widgets/destination_sheet.dart';
import 'package:navi/widgets/scenic_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/wish_phone.dart';

/// A phone whose scenic route and outing come when the test says so.
class _Phone extends WishPhone {
  final answers = {for (final w in RouteWish.nice) w: Completer<RouteResult?>()};
  _Phone(super.file);

  @override
  Future<List<RouteResult>> wished(
    LatLng from,
    LatLng to,
    List<RouteWish> wishes, {
    double? heading,
    List<LatLng> avoid = const [],
    List<List<LatLng>> refused = const [],
    List<LatLng> back = const [],
    List<List<LatLng>> closed = const [],
    List<LatLng> keep = const [],
  }) async {
    final answer = answers[wishes.first];
    if (answer == null) return super.wished(from, to, wishes);
    return [
      ?(await answer.future)?.copyWith(wishes: {wishes.first}),
    ];
  }
}

SightOnWay _sight(SightKind kind, String name, double along, SightStop stop) =>
    SightOnWay(kind: kind, name: name, at: at(along, 600), along: along, right: true, stop: stop);

/// The place below the plain routes for the scenic route and the outing.
void main() {
  late Directory tmp;
  late _Phone phone;
  late NaviController c;
  late RouteResult scenic, outing;

  setUp(() {
    lightClock = () => DateTime.utc(2026, 6, 21, 11);
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('navi_cards');
    final file = '${tmp.path}/a.pack';
    writePack(file, const [
      TestWay(1, [(0, 0), (3000, 0)], tags: {'highway': 'primary'}),
      TestWay(2, [(0, 0), (0, 600), (3000, 600), (3000, 0)], tags: {'highway': 'secondary'}),
      TestWay(3, [(0, 0), (0, -900), (3000, -900), (3000, 0)], tags: {'highway': 'secondary'}),
    ]);
    phone = _Phone(file);
    RouteResult over(double e) =>
        (OfflineRouter.calculate([file], [at(0, 0), at(1500, e), at(3000, 0)], null, 60)).route!;
    scenic = over(600).copyWith(
      scenes: RouteScenes(
        country: true,
        lands: const {NiceLand.forest},
        sights: [
          _sight(SightKind.castle, 'Burg Eppstein', 1000, SightStop.pass),
          _sight(SightKind.view, 'Rossert', 2000, SightStop.halt),
        ],
      ),
    );
    outing = over(-900).copyWith(
      scenes: RouteScenes(
        lands: const {NiceLand.forest, NiceLand.vineyards, NiceLand.water},
        sights: [
          for (final n in [500.0, 900.0, 1500.0]) _sight(SightKind.castle, 'Burg $n', n, SightStop.walk),
          _sight(SightKind.view, 'Blick', 2000, SightStop.walk),
          _sight(SightKind.town, 'Königstein', 2500, SightStop.walk),
        ],
      ),
    );
    final off = MockClient((_) async => throw const SocketException('no network'));
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: off),
      router: RoutingService(client: off, localRouter: phone),
      storage: StorageService(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: off),
      traffic: TrafficService(client: off),
    );
  });
  tearDown(() {
    lightClock = DateTime.now;
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  final shots = Platform.environment['NAVI_SHOTS'];

  Future<void> show(WidgetTester tester, Size size, double scale, bool dark) async {
    if (shots != null) {
      await tester.runAsync(() async {
        final dir = '${Platform.environment['HOME']}/.local/share/flutter/bin/cache/artifacts/material_fonts';
        for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
          await (FontLoader(f)..addFont(File('$dir/$n').readAsBytes().then(ByteData.sublistView))).load();
        }
      });
    }
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Königstein', subtitle: 'Hessen', location: at(3000, 0)));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    final sheet = ListenableBuilder(
      listenable: c,
      builder: (_, _) => DestinationSheet(controller: c, onSaved: (_) {}, onShowStep: (_) {}),
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: dark ? Brightness.dark : Brightness.light,
          fontFamily: shots == null ? null : 'Roboto',
        ),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: size.width > size.height
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 340,
                      height: size.height,
                      child: Material(child: sheet),
                    ),
                  )
                : Align(alignment: Alignment.bottomCenter, child: sheet),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> answer(WidgetTester tester, RouteWish wish, RouteResult? route) async {
    phone.answers[wish]!.complete(route);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    expect(tester.takeException(), isNull);
    if (shots == null) return;
    final size = tester.view.physicalSize;
    for (final part in ['oben', 'unten']) {
      final places = find.byWidgetPredicate((w) => w is ScenicCard || w is ScenicPlace);
      final last = find.text(ScenicTexts.note);
      if (part == 'unten') {
        await tester.ensureVisible(last.evaluate().isEmpty ? places.last : last);
        await tester.pump();
      }
      await tester.runAsync(() async {
        final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(Offset.zero & size);
        final b = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/${name}_$part.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }
  }

  Finder place(String text) => find.ancestor(of: find.text(text), matching: find.byType(ScenicPlace));
  final cards = find.byType(ScenicCard), places = find.byType(ScenicPlace);

  for (final (size, scale, dark) in [
    (const Size(360, 600), 1.0, false),
    (const Size(411, 915), 1.0, true),
    (const Size(915, 411), 1.0, false),
    (const Size(411, 915), 2.0, false),
  ]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}_$scale';
    testWidgets('$name: one after the other, the one chosen stays', (tester) async {
      await show(tester, size, scale, dark);
      expect(places, findsNWidgets(2));
      if (scale > 1) expect(find.text('Auto'), findsNothing, reason: 'only the symbols');
      expect(tester.getSize(places.last).height, greaterThanOrEqualTo(80));
      await shot(tester, '${name}_1suche');
      await answer(tester, RouteWish.scenic, scenic);
      expect(cards, findsOneWidget);
      expect(find.text('Suche einen schönen Ausflug …'), findsOneWidget);
      await tester.ensureVisible(cards);
      await tester.pump();
      await tester.tapAt(tester.getTopLeft(cards) + const Offset(40, 20));
      await tester.pump();
      expect(c.plan.wish, RouteWish.scenic);
      await answer(tester, RouteWish.outing, outing);
      expect(cards, findsNWidgets(2));
      expect(c.route!.wishes, {RouteWish.scenic});
      expect(find.text('1 Aussichtspunkt · 1 Burg · Wald'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(ScenicTexts.list)).dy,
        greaterThan(tester.getBottomLeft(cards.last).dy),
        reason: 'below both, so no card moves away',
      );
      expect(tester.getRect(find.text('Starten')).bottom, lessThan(size.height));
      await shot(tester, '${name}_2beide');
    });

    testWidgets('$name: the same way is one card with both names', (tester) async {
      await show(tester, size, scale, dark);
      await answer(tester, RouteWish.scenic, scenic);
      await answer(tester, RouteWish.outing, scenic.copyWith(scenes: outing.scenes));
      expect(places, findsNothing);
      expect(cards, findsOneWidget);
      expect(find.text('Schönste · Ausflug'), findsOneWidget);
      await shot(tester, '${name}_3gleich');
    });

    testWidgets('$name: where nothing was found a line is enough, once both are done', (tester) async {
      await show(tester, size, scale, dark);
      await answer(tester, RouteWish.scenic, null);
      expect(
        tester.getSize(place('Keine schönere Strecke gefunden')).height,
        greaterThanOrEqualTo(80),
        reason: 'nothing jumps',
      );
      await answer(tester, RouteWish.outing, outing);
      expect(cards, findsOneWidget);
      if (scale == 1) expect(tester.getSize(place('Keine schönere Strecke gefunden')).height, lessThan(80));
      await shot(tester, '${name}_4eineleer');
    });
  }

  testWidgets('neither of them: one line', (tester) async {
    await show(tester, const Size(411, 915), 1, false);
    await answer(tester, RouteWish.scenic, null);
    await answer(tester, RouteWish.outing, null);
    expect(places, findsOneWidget);
    expect(find.text('Keine schöne Strecke, kein Ausflug'), findsOneWidget);
    await shot(tester, '411x915_5keine');
  });

  testWidgets('after nightfall the reason is the dark', (tester) async {
    lightClock = () => DateTime.utc(2026, 12, 12, 22); // new moon
    await show(tester, const Size(411, 915), 1, false);
    await answer(tester, RouteWish.scenic, null);
    await answer(tester, RouteWish.outing, null);
    expect(find.text('Zu dunkel für Aussicht und Ausflug'), findsOneWidget);
  });

  test('what is said when there is none, by day and in the dark', () {
    ({String shown, String spoken}) of(List<RouteWish> w, bool dark) =>
        ScenicTexts.place(w, searching: false, dark: dark);
    expect(
      [
        for (final w in RouteWish.nice) of([w], true).shown,
      ],
      ['Zu dunkel für eine schöne Strecke', 'Im Dunkeln kein Ausflug'],
    );
    expect(of(RouteWish.nice, true).shown, 'Zu dunkel für Aussicht und Ausflug');
    expect(of(RouteWish.nice, false).spoken, 'Schönste Route und Ausflug: Diesmal nichts gefunden.');
  });
}
