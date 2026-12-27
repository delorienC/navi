import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/parking.dart';
import 'package:navi/services/week_hours.dart';
import 'package:navi/logic/parking_choice.dart';
import 'package:navi/logic/parking_permit.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/street_parking.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/screens/map_screen.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_parking.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/parking_list.dart';
import 'package:navi/widgets/free_drive_overlay.dart';
import 'package:navi/widgets/map_menu.dart';
import 'package:navi/texts_local_route.dart';
import 'package:navi/widgets/parking_ways_layer.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:navi/widgets/user_marker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/parking_writer.dart';
import 'support/wish_phone.dart';

const _side = {'highway': 'residential'};

/// The goal is at (3000, 0) on the main road. Before it Gartenweg (2600) and
/// Lindenweg (2800) lead east, joined by Querweg; a garage lies beyond the goal.
const _roads = [
  TestWay(
    1,
    [(0, 0), (2400, 0), (2600, 0), (2800, 0), (3000, 0), (3200, 0), (3600, 0)],
    tags: {'highway': 'primary'},
    name: 'Hauptstraße',
  ),
  TestWay(2, [(2600, 0), (2600, 300)], tags: _side, name: 'Gartenweg'),
  TestWay(3, [(2800, 0), (2800, 300)], tags: _side, name: 'Lindenweg'),
  TestWay(4, [(2600, 300), (2800, 300)], tags: _side, name: 'Querweg'),
  TestWay(5, [(3200, 0), (3200, 80)], tags: _side),
  TestWay(6, [(2400, 0), (2400, -300)], tags: _side, name: 'Nirgendwo'),
];
final _streets = [
  street('Gartenweg', at(2600, 100), at(2600, 220)),
  street('Lindenweg', at(2800, 100), at(2800, 220), fee: ParkingFee.free, longest: const Duration(hours: 2)),
];
final _garage = Parking(ParkingKind.underground, at(3200, 80), name: 'Markt', fee: ParkingFee.paid);

/// Looking for a place to park without a destination: all ways in
/// grey, the likeliest in blue; who drives past gets the next one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late NaviController c;
  late TestVoice voice;
  late DateTime time;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ParkingChoice.forget();
    ParkingPermit.instance
      ..forget()
      ..now = () => DateTime(2026, 6, 24, 17);
    ParkingFile.override = parkingBytes([_garage]);
    StreetParkingFile.override = streetParkingBytes(_streets);
    tmp = Directory.systemTemp.createTempSync('navi_ways');
    writePack('${tmp.path}/a.pack', _roads);
    time = DateTime(2026, 1, 1, 12);
    final off = MockClient((_) async => throw const SocketException('no network'));
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: off),
      router: RoutingService(client: off, localRouter: WishPhone('${tmp.path}/a.pack')),
      storage: StorageService(),
      voice: voice = TestVoice(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: off),
      traffic: TrafficService(client: off),
    );
  });
  tearDown(() {
    ParkingFile.override = StreetParkingFile.override = null;
    ParkingChoice.forget();
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  /// Along [places] at 10 m/s, one position a second.
  Future<void> go(List<(num, num)> places) async {
    for (var i = 0; i + 1 < places.length; i++) {
      final (a, b) = (places[i], places[i + 1]);
      final n = b.$1 - a.$1, e = b.$2 - a.$2, long = math.sqrt(n * n + e * e);
      for (var m = 0.0; m < long; m += 10) {
        time = time.add(const Duration(seconds: 1));
        c.applyPosition(
          at(a.$1 + n * m / long, a.$2 + e * m / long),
          speed: 10,
          heading: (math.atan2(e, n) * 180 / math.pi) % 360,
          accuracy: 5,
          time: time,
        );
        await Future<void>.delayed(Duration.zero);
        while (c.parkWays.searching) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      }
    }
  }

  Future<void> free() async {
    await go([(1000, 0), (1200, 0), (2450, 0)]);
    expect(c.free.active, isTrue);
  }

  bool blueEndsAt(int n, int e) => distanceMeters(c.route!.points.last, at(n, e)) < 5;

  test('without a destination: ways to all of them, the likeliest is driven', () async {
    await free();
    expect(await c.parkWays.toggle(), isNull);
    final w = c.parkWays;
    expect({for (final x in w.ways) x.place.name}, {'Gartenweg', 'Lindenweg', 'Markt'});
    expect(
      (w.roaming, c.navigating, c.dest, w.followed?.place.name),
      (true, true, null, 'Gartenweg'),
      reason: 'soonest there',
    );
    expect(blueEndsAt(2600, 220), isTrue);
    expect(voice.said, contains(ParkingTexts.onWaySpoken));
  });

  test('who turns off elsewhere gets that one, who drives past the next', () async {
    await free();
    await c.parkWays.toggle();
    await go([(2450, 0), (2690, 0)]);
    expect(c.parkWays.followed?.place.name, isNot('Gartenweg'), reason: 'driven past it');
    await go([(2690, 0), (2800, 0), (2800, 60)]);
    expect(c.parkWays.followed?.place.name, 'Lindenweg');
    await go([(2800, 60), (2800, 300)]);
    expect(c.navigating, isTrue);
    expect(c.parkWays.followed?.place.name, isNot('Lindenweg'), reason: 'nothing free there');
    expect(voice.said, isNot(contains(Texts.arrivedAnnouncement)));
    expect(voice.said.where((s) => s == ParkingTexts.onWaySpoken), hasLength(1));
  });

  test('past a garage: on to the next one', () async {
    StreetParkingFile.override = streetParkingBytes([]);
    ParkingFile.override = parkingBytes([_garage, Parking(ParkingKind.open, at(3590, 0), name: 'Nord')]);
    await go([(1000, 0), (1200, 0), (2900, 0)]);
    await c.parkWays.toggle();
    expect(c.parkWays.followed?.place.name, 'Markt');
    await go([(2900, 0), (3400, 0)]);
    expect(c.parkWays.followed?.place.name, 'Nord');
    expect(blueEndsAt(3590, 0), isTrue);
  });

  test('a car park beside the road is full: driving on leads to the next one', () async {
    StreetParkingFile.override = streetParkingBytes([]);
    ParkingFile.override = parkingBytes([
      Parking(ParkingKind.open, at(3000, 0), name: 'Mitte'),
      Parking(ParkingKind.open, at(3590, 0), name: 'Nord'),
    ]);
    await go([(1000, 0), (1200, 0), (2700, 0)]);
    await c.parkWays.toggle();
    expect(c.parkWays.followed?.place.name, 'Mitte');
    await go([(2700, 0), (3010, 0)]);
    expect((c.nav!.arrived, c.parkWays.followed?.place.name), (true, 'Mitte'));
    await go([(3010, 0), (3120, 0)]);
    expect(c.parkWays.followed?.place.name, 'Nord');
  });

  test('the only place near is full: driving on finds one that was too far before', () async {
    StreetParkingFile.override = streetParkingBytes([]);
    ParkingFile.override = parkingBytes([
      Parking(ParkingKind.open, at(2400, 0), name: 'Mitte'),
      Parking(ParkingKind.open, at(3590, 0), name: 'Nord'),
    ]);
    await go([(1000, 0), (1200, 0), (2100, 0)]);
    await c.parkWays.toggle();
    expect(c.parkWays.ways.single.place.name, 'Mitte');
    await go([(2100, 0), (2800, 0)]);
    expect(c.parkWays.followed?.place.name, 'Nord');
    expect(c.nav!.arrived, isFalse);
  });

  test('a second tap ends the search, the free drive goes on', () async {
    await free();
    await c.parkWays.toggle();
    await go([(2450, 0), (2500, 0)]);
    expect(await c.parkWays.toggle(), isNull);
    expect(
      (c.parkWays.on, c.parkWays.roaming, c.navigating, c.free.active, c.dest, c.route),
      (false, false, false, true, null, null),
    );
    await go([(2500, 0), (2560, 0)]);
    expect(c.free.active, isTrue);
  });

  test('nothing near: says so, the free drive goes on', () async {
    ParkingFile.override = parkingBytes([]);
    StreetParkingFile.override = streetParkingBytes([]);
    await free();
    expect(await c.parkWays.toggle(), ParkingTexts.none);
    expect((c.parkWays.on, c.navigating, c.free.active), (false, false, true));
  });

  test('standing, as after arriving, too; what is chosen on the map is driven', () async {
    c.applyPosition(at(2450, 0));
    expect(ParkButton.shown(c), isTrue);
    await c.parkWays.toggle();
    expect(c.navigating, isTrue);
    c.parkWays.choose(c.parkWays.ways.firstWhere((w) => w.place.name == 'Markt'));
    expect(c.parkWays.followed?.place.name, 'Markt');
    expect(blueEndsAt(3200, 80), isTrue);
    expect(c.parkWays.roaming, isTrue);
  });

  test('not offered on foot and on fast roads', () async {
    expect(ParkButton.shown(c), isFalse, reason: 'no position yet');
    void at_(double kmh) =>
        c.applyPosition(at(100, 0), speed: kmh / 3.6, heading: 0, time: time = time.add(const Duration(seconds: 1)));
    for (final (kmh, shown) in [(40.0, true), (58.0, true), (70.0, false), (55.0, false), (45.0, true)]) {
      at_(kmh);
      expect(ParkButton.shown(c), shown, reason: '$kmh');
    }
    c.setMode(TravelMode.foot);
    expect(ParkButton.shown(c), isFalse);
  });

  testWidgets('parked beside a place: the search ends, a traffic light does not end it', (tester) async {
    await tester.runAsync(() async {
      await free();
      await c.parkWays.toggle();
      await go([(2450, 0), (2600, 0), (2600, 110)]);
    });
    void stand(int n, int e) => c.applyPosition(at(n, e), accuracy: 5);
    stand(2500, 0);
    await tester.pump(const Duration(seconds: 90));
    expect(c.navigating, isTrue);
    stand(2600, 110);
    await tester.pump(const Duration(seconds: 50));
    expect(c.navigating, isTrue);
    await tester.pump(const Duration(seconds: 15));
    expect((c.navigating, c.parkWays.roaming), (false, false));
    await tester.pump(const Duration(seconds: 40));
  });

  for (final (size, scale, dark) in [
    (const Size(412, 915), 1.0, false),
    (const Size(360, 640), 1.5, true),
    (const Size(915, 412), 1.0, false),
    (const Size(640, 360), 1.5, true),
  ]) {
    testWidgets('search $size x$scale dark $dark', (tester) async {
      StreetParkingFile.override = streetParkingBytes([
        ..._streets,
        street(
          'Am Markt',
          at(2700, 0),
          at(2780, 0),
          rule: const ParkingRule(zone: '7', hours: WeekHours([(31, 28, 40), (31, 64, 88)])),
        ),
      ]);
      final shots = Platform.environment['NAVI_SHOTS'];
      final channels = tester.binding.defaultBinaryMessenger;
      const sensors = 'dev.fluttercommunity.plus/sensors/';
      for (final name in ['method', 'accelerometer', 'user_accel', 'gyroscope', 'magnetometer', 'barometer']) {
        channels.setMockMethodCallHandler(MethodChannel('$sensors$name'), (_) async => null);
      }
      channels.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => Directory.systemTemp.path,
      );
      await tester.runAsync(() async {
        final dir = '${Platform.environment['HOME']}/.local/share/flutter/bin/cache/artifacts/material_fonts';
        for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
          await (FontLoader(f)..addFont(File('$dir/$n').readAsBytes().then(ByteData.sublistView))).load();
        }
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> settle([int n = 10]) async {
        for (var i = 0; i < n; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> shot(String name) async {
        expect(tester.takeException(), isNull);
        if (shots == null) return;
        await tester.runAsync(() async {
          final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(Offset.zero & size);
          final b = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/suche_${size.width.toInt()}_${scale}_${dark}_$name.png')
              .writeAsBytesSync(b!.buffer.asUint8List());
        });
      }

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: routeBlue,
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            fontFamily: 'Roboto',
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: MapScreen(controller: c),
        ),
      );
      await settle();
      await tester.runAsync(() async => c.applyPosition(at(1000, 0), time: time));
      await settle();
      expect(find.byType(ParkButton), findsOneWidget, reason: 'standing');
      await shot('0_stand');
      await tester.runAsync(free);
      await settle(20);
      final park = tester.getRect(find.byType(ParkButton));
      for (final o in [find.byType(Speedometer), find.byType(MapMenu)]) {
        expect(park.overlaps(tester.getRect(o.first)), isFalse, reason: '$o $park ${tester.getRect(o.first)}');
      }
      await shot('1_frei');
      await tester.runAsync(() async {
        await tester.tap(find.byType(ParkButton));
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await go([(2450, 0), (2480, 0)]);
      });
      await settle(20);
      expect(c.parkWays.roaming, isTrue);
      expect(find.byType(FreeDriveStrip), findsNothing);
      expect(find.textContaining(ParkingTexts.onWay), findsOneWidget);
      expect(find.byIcon(Icons.location_on), findsNothing);
      final now = tester.getRect(find.byType(ParkButton));
      for (final o in [
        find.byIcon(Icons.close),
        find.byType(UserMarker),
        find.byIcon(Icons.navigation).last,
        find.byType(MapMenu),
      ]) {
        expect(now.overlaps(tester.getRect(o.first)), isFalse, reason: '$o');
      }
      expect(find.text(LocalRouteTexts.banner), findsNothing, reason: 'says nothing about parking');
      await shot('2_suche');
      final other = c.parkWays.ways.firstWhere((w) => w.place.name == 'Lindenweg');
      unawaited(showParkingWay(tester.element(find.byType(ParkingSignsLayer)), c, other));
      await settle(5);
      expect(find.textContaining('entfernt'), findsNWidgets(2));
      expect(find.textContaining('zu Fuß'), findsNothing);
      await shot('3_karte');
      await tester.runAsync(() async => tester.tap(find.text(ParkingTexts.lead)));
      await settle(5);
      expect((c.parkWays.roaming, c.parkWays.followed?.place.name), (true, 'Lindenweg'));
      await tester.runAsync(() async => tester.tap(find.byType(ParkButton)));
      await settle(5);
      expect(find.byType(FreeDriveStrip), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 100));
    });
  }
}
