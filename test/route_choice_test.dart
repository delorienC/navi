import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/arrow_anchor.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/scenery.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/texts_scenic.dart';
import 'package:navi/logic/destination_planner.dart';
import 'package:navi/widgets/scenic_card.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_route_choice.dart';
import 'package:navi/widgets/destination_sheet.dart';
import 'package:navi/widgets/sights_layer.dart';
import 'package:navi/widgets/status_strips.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/scenery_writer.dart';
import 'support/wish_phone.dart';

void main() {
  late Directory tmp;
  late WishPhone phone;
  late NaviController c;
  const lights = [(500, 0), (1000, 0), (1500, 0), (2000, 0), (2500, 0)];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('navi_choice');
    writePack('${tmp.path}/a.pack', const [
      TestWay(1, [(0, 0), (3000, 0)], tags: {'highway': 'primary'}),
      TestWay(2, [(0, 0), (0, 150), (3000, 150), (3000, 0)], tags: {'highway': 'primary'}),
      TestWay(3, [(0, 0), (1500, -30), (3000, 0)], tags: {'highway': 'residential'}),
      TestWay(4, [(0, 0), (0, -300), (3000, -300), (3000, 0)], tags: {'highway': 'secondary'}),
    ]);
    phone = WishPhone('${tmp.path}/a.pack', lights: [
      for (final (n, e) in lights) ...[(at(n, e).latitude * 1e5).round(), (at(n, e).longitude * 1e5).round()]
    ], scenery: sceneryBytes(land: landAlong(at(0, -300), at(3000, -300), Land.water), sights: [
      view(at(700, -300)), view(at(1500, -300)), Sight(SightKind.castle, at(2000, -350), 'Burg Test'),
    ]), start: DateTime.utc(2026, 6, 21, 11));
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
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  Future<void> choose() async {
    c.applyPosition(at(0, 0));
    await c.selectPlace(Place(name: 'Siegburg', subtitle: 'Nordrhein-Westfalen', location: at(3000, 0)));
    await Future<void>.delayed(Duration.zero);
  }

  test('a destination brings the wishes, the chosen one stays for the drive', () async {
    await choose();
    expect(c.plan.optionsPending, isFalse);
    expect({for (final r in c.routes) ...r.wishes}, RouteWish.values.toSet());
    expect(c.plan.scenic, ScenicSearch.found);
    expect(c.routes.last.wishes, {RouteWish.scenic});
    expect(phone.asked, [RouteWish.plain, [RouteWish.scenic]]);
    expect(c.selected, 0);
    expect(c.route!.wishes, contains(RouteWish.fastest));
    final easy = c.routes.indexWhere((r) => r.wishes.contains(RouteWish.easy));
    expect(easy, greaterThan(0));
    c.selectRoute(easy);
    expect(c.plan.wish, RouteWish.easy);
    c.startNavigation();
    expect(c.engine!.route.wishes, contains(RouteWish.easy));
    expect(c.plan.wish, RouteWish.easy);
  });

  test('the scenic route is kept for the drive', () async {
    await choose();
    c.selectRoute(c.routes.length - 1);
    expect(c.plan.wish, RouteWish.scenic);
    c.startNavigation();
    expect(c.engine!.route.scenes!.count(SightKind.view), 2);
  });

  testWidgets('on the drive a strip names the castle ahead', (tester) async {
    await tester.runAsync(() async {
      await choose();
      c.selectRoute(c.routes.length - 1);
      c.startNavigation();
      for (final (i, n) in [1500, 1520, 1540].indexed) {
        c.applyPosition(at(n, -300), speed: 15, heading: 0, time: DateTime(2026, 1, 1, 12, 0, i));
      }
    });
    c.session.infos..seen('offline')..seen('stored');
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatusStrips(controller: c, onOpen: (_) {}))));
    expect(find.text('Burg Test'), findsOneWidget);
    expect(find.text('links · im Vorbeifahren zu sehen'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.text('Burg Test'), findsNothing, reason: 'it goes by itself');
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async => c.stopNavigation());
  });

  testWidgets('before the drive a tap on a sign of the map tells what it is', (tester) async {
    await tester.runAsync(choose);
    c.selectRoute(c.routes.length - 1);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FlutterMap(
                options: MapOptions(initialCenter: at(2000, -350), initialZoom: 15), children: [SightsLayer(controller: c)]))));
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    expect(find.text('Burg Test'), findsOneWidget);
    expect(find.textContaining('links · im Vorbeifahren zu sehen', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('what comes after the start changes nothing', () async {
    c.applyPosition(at(0, 0));
    final going = c.selectPlace(Place(name: 'Ziel', subtitle: '', location: at(3000, 0)));
    while (c.route == null) {
      await Future<void>.microtask(() {});
    }
    c.startNavigation();
    final one = c.route;
    await going;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(c.route, same(one));
    expect(c.plan.optionsPending, isFalse);
  });

  test('a place shown on the map lies in its free part', () {
    expect(freeMapCenter(const Size(411, 915), sheet: 500), const Offset(0, -195));
    expect(freeMapCenter(const Size(900, 400), sheet: 500), Offset.zero);
  });

  test('texts: names, lights, read aloud', () {
    expect(RouteChoiceTexts.name({RouteWish.easy, RouteWish.fastest}), 'Schnellste · Bequemste');
    expect(RouteChoiceTexts.name(RouteWish.plain.toSet()), 'Alle vier');
    expect([for (final n in [0, 1, 7]) RouteChoiceTexts.lights(n)], ['ohne Ampeln', '1 Ampel', '7 Ampeln']);
    expect(
        RouteChoiceTexts.semantics({RouteWish.fastest, RouteWish.shortest},
            seconds: 3660, metres: 18400, lights: 1, chosen: true),
        'Schnellste und kürzeste Route, 1 Stunde 1 Minute, 18 Kilometer, 1 Ampel. Ausgewählt.');
  });

  testWidgets('while it is looked for and when there is none the place stays as high', (tester) async {
    for (final (searching, dark, text) in [
      (true, false, ScenicTexts.pending), (false, false, ScenicTexts.none), (false, true, ScenicTexts.noneDark),
    ]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: Center(child: ScenicPlace(searching: searching, dark: dark, height: 84)))));
      expect(find.text(text), findsOneWidget);
      expect(tester.getSize(find.byType(ScenicPlace)).height, 84);
    }
  });

  for (final (size, scale, dark) in [
    (const Size(411, 915), 1.0, false),
    (const Size(411, 915), 1.0, true),
    (const Size(360, 640), 1.0, false),
    (const Size(360, 640), 2.0, false),
    (const Size(375, 667), 1.3, true),
  ]) {
    testWidgets('sheet $size x$scale dark $dark: the cards fit, a tap chooses, "Starten" is seen', (tester) async {
      final shots = Platform.environment['NAVI_SHOTS'];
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
      await tester.runAsync(choose);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, fontFamily: shots == null ? null : 'Roboto'),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ListenableBuilder(
                listenable: c,
                builder: (_, _) => DestinationSheet(controller: c, onSaved: (_) {}, onShowStep: (_) {}),
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('Starten')).bottom, lessThan(size.height));
      expect(tester.getTopLeft(find.byType(DestinationSheet)).dy, greaterThan(100), reason: 'some map stays');
      final easy = find.textContaining(RouteChoiceTexts.names[RouteWish.easy]!);
      await tester.ensureVisible(easy);
      await tester.pump();
      await tester.tap(easy);
      await tester.pump();
      expect(c.route!.wishes, contains(RouteWish.easy));
      final nice = find.byType(ScenicCard);
      expect(tester.getSize(nice).width, greaterThan(size.width - 60), reason: 'the whole width');
      await tester.ensureVisible(nice);
      await tester.pump();
      expect(find.text('2 Aussichtspunkte · 1 Burg · am Wasser'), findsOneWidget);
      await tester.tap(nice);
      await tester.pump();
      expect(c.route!.wishes, {RouteWish.scenic});
      expect(find.text(ScenicTexts.note), findsOneWidget);
      final list = find.text(ScenicTexts.list);
      await tester.ensureVisible(list);
      await tester.pump();
      await tester.tap(list);
      await tester.pumpAndSettle();
      expect(find.text('Burg Test'), findsOneWidget);
      Navigator.of(tester.element(find.text('Burg Test'))).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (shots != null) {
        await tester.runAsync(() async {
          final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(Offset.zero & size);
          final b = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/${size.width.toInt()}_${scale}_$dark.png').writeAsBytesSync(b!.buffer.asUint8List());
        });
      }
    });
  }
}
