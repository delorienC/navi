import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/parking_ways.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/parking.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/street_parking.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/screens/map_screen.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_parking.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/parking_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/parking_writer.dart';
import 'support/wish_phone.dart';

const _side = {'highway': 'residential'};

/// The goal is at (3000, 0) on the main road. Before it Gartenweg (2600) and
/// Lindenweg (2800) lead east, joined by Querweg; a garage lies beyond the goal.
const _roads = [
  TestWay(1, [(0, 0), (2400, 0), (2600, 0), (2800, 0), (3000, 0), (3200, 0), (3600, 0)], tags: {'highway': 'primary'}, name: 'Hauptstraße'),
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the file of the streets', () {
    final file = StreetParkingFile(streetParkingBytes([..._streets, street('', at(0, 0), at(0, 50), oneWay: true)]));
    final near = file.near(at(3000, 0), 600);
    expect([for (final p in near) p.$1.name], ['Lindenweg', 'Gartenweg']);
    final p = near.first.$1;
    expect((p.fee, p.longest, p.oneWay), (ParkingFee.free, const Duration(hours: 2), false));
    expect(distanceTo(p.stretch!.$2, at(2800, 220)), lessThan(2));
    expect(near.first.$2, closeTo(256, 3));
    expect(file.near(at(0, 0), 100).single.$1.oneWay, isTrue);
    expect(() => StreetParkingFile(Uint8List.fromList('no file at all'.codeUnits)), throwsFormatException);
  });

  group('which', () {
    List<String> names(List<(Parking, double)> near, {bool bike = false, Set<LatLng> driven = const {}}) =>
        [for (final o in ParkingWays.pick(near, motorbike: bike, driven: driven)) '${o.place.kind.name} ${o.place.name}'];
    (Parking, double) street_(String name, int east, double far) => (street(name, at(0, east), at(0, east + 80)), far);
    final many = [
      for (var i = 0; i < 9; i++) street_('Am Ring', i * 90, 50.0 + i),
      street_('Allee', 5000, 90),
      (Parking(ParkingKind.open, at(500, 0)), 300.0),
      (Parking(ParkingKind.underground, at(700, 0), name: 'Markt'), 700.0),
    ];
    test('every kind, no street twice while there is another, six at most', () {
      expect(names(many), ['street Am Ring', 'street Am Ring', 'street Am Ring', 'street Allee', 'open ', 'underground Markt']);
      expect(names(many.sublist(0, 2)), ['street Am Ring'], reason: 'the next one is the same place');
    });
    test('a motorbike: no garages; what was driven along is left out', () {
      expect(names([...many, (Parking(ParkingKind.motorbike, at(9, 9)), 800.0)], bike: true),
          allOf(contains('motorbike '), isNot(contains('underground Markt'))));
      expect(names(many.sublist(9), driven: {many[9].$1.at}), ['open ', 'underground Markt']);
    });
  });

  test('texts', () {
    expect(ParkingTexts.name(_streets.first), 'Am Straßenrand');
    expect(ParkingTexts.under(_streets.first, 200), 'Gartenweg · 200 m zu Fuß');
    expect(ParkingTexts.sign(_streets.first), 'Am Straßenrand, Gartenweg');
    expect(ParkingTexts.sign(Parking(ParkingKind.open, at(0, 0))), 'Parkplatz');
    for (final said in [ParkingTexts.onWaySpoken, for (final k in ParkingKind.values) ParkingTexts.reachedSpoken(k)]) {
      expect(parseVoiceCommand(said), isNull, reason: 'Navi must not obey itself');
    }
  });

  group('driving', () {
    late Directory tmp;
    late NaviController c;
    late TestVoice voice;
    late DateTime time;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ParkingWays.forget();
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
      ParkingWays.forget();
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
          c.applyPosition(at(a.$1 + n * m / long, a.$2 + e * m / long),
              speed: 10, heading: (math.atan2(e, n) * 180 / math.pi) % 360, accuracy: 5, time: time);
          await Future<void>.delayed(Duration.zero);
          while (c.parkWays.searching) {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
        }
      }
    }

    Future<void> start() async {
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
      c.startNavigation();
      await go([(0, 0), (30, 0), (2450, 0)]);
      expect(await c.parkWays.toggle(), isNull);
    }

    test('the ways are there, the blue route stays', () async {
      final asked = <List<LatLng>>[];
      c.onCamera = (r) => r.places.isEmpty ? null : asked.add(r.places);
      await start();
      final w = c.parkWays;
      expect({for (final x in w.ways) x.place.name}, {'Gartenweg', 'Lindenweg', 'Markt'});
      expect((w.on, w.followed, c.dest!.name), (true, null, 'Rathaus'));
      expect(c.route!.points.last.latitude, closeTo(at(3000, 0).latitude, 1e-4));
      expect(asked.single, hasLength(4), reason: 'the car and three signs');
      final linden = w.ways.firstWhere((x) => x.place.name == 'Lindenweg');
      expect(linden.route.distance, closeTo(350 + 220, 15), reason: 'along all the spaces, by the shorter way');
      await go([(2450, 0), (2560, 0)]);
      expect(w.followed, isNull);
    });

    test('who turns into a grey way is led along it: no word of turning round', () async {
      await start();
      await go([(2450, 0), (2600, 0)]);
      voice.said.clear();
      await go([(2600, 0), (2600, 60)]);
      final w = c.parkWays;
      expect(w.followed?.place.name, 'Gartenweg');
      expect(voice.said.first, ParkingTexts.onWaySpoken);
      expect((c.nav!.offRoute, c.rerouting, c.dest!.name), (false, false, 'Rathaus'));
      expect(w.home!.points.last.latitude, closeTo(at(3000, 0).latitude, 1e-4), reason: 'still blue');
      expect(voice.said, isNot(contains(ParkingTexts.reachedSpoken(ParkingKind.street))));
      await go([(2600, 60), (2600, 130)]);
      expect(voice.said.where((s) => s == ParkingTexts.reachedSpoken(ParkingKind.street)), hasLength(1));
      expect(voice.said.join().toLowerCase(), isNot(contains('wenden')));
      expect(voice.said.where((s) => s == ParkingTexts.onWaySpoken), hasLength(1));
    });

    test('nothing free: at the end of the spaces it goes on, to the next ones', () async {
      await start();
      await go([(2450, 0), (2600, 0), (2600, 240)]);
      final w = c.parkWays;
      expect(voice.said, isNot(contains(Texts.arrivedAnnouncement)));
      expect((w.followed, c.navigating, c.session.arrivalHandled), (null, true, false));
      expect({for (final x in w.ways) x.place.name}, {'Lindenweg', 'Markt'});
      expect(c.nav!.offRoute, isFalse);
      expect(c.route!.points.last.latitude, closeTo(at(3000, 0).latitude, 1e-4));
    });

    test('back on the blue route it leads to the goal again', () async {
      await start();
      await go([(2450, 0), (2600, 0), (2600, 60)]);
      expect(c.parkWays.followed, isNotNull);
      await go([(2600, 60), (2600, 0), (2700, 0)]);
      expect(c.parkWays.followed, isNull);
      expect(c.route!.points.last.latitude, closeTo(at(3000, 0).latitude, 1e-4));
    });

    test('on at the goal: driving on, the navigation does not end, the garage is found', () async {
      await start();
      await go([(2450, 0), (3010, 0)]);
      expect(c.nav!.arrived, isTrue);
      await go([(3010, 0), (3060, 0)]);
      expect(c.navigating, isTrue);
      await go([(3060, 0), (3200, 0), (3200, 80)]);
      expect(c.parkWays.followed?.place.name, 'Markt');
      expect(voice.said.last, ParkingTexts.reachedSpoken(ParkingKind.underground));
      expect(voice.said.where((s) => s == Texts.arrivedAnnouncement), hasLength(1));
      expect(voice.said.skip(voice.said.indexOf(Texts.arrivedAnnouncement) + 1).join(), isNot(contains('Ihr Ziel')));
    });

    test('at the goal the time to end begins anew with every metre driven, not when standing', () async {
      await start();
      await go([(2450, 0), (3000, 0)]);
      expect(c.nav!.arrived, isTrue);
      var ended = false;
      c.session
        ..halt()
        ..arrive(const Duration(milliseconds: 500), () => ended = true);
      for (var n = 2993; n < 3000; n++) { // still on the blue route
        await go([(n, 0), (n + 1, 0)]);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(ended, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(ended, isTrue);
    });

    test('a road that is no grey way: new ways from there', () async {
      await start();
      c.parkWays.clear();
      await c.parkWays.toggle();
      final before = c.parkWays.ways.first.route;
      c.applyPosition(at(2400, 0), speed: 10, heading: 270, accuracy: 5);
      await go([(2400, 0), (2400, -160)]);
      expect(c.parkWays.ways.first.route, isNot(same(before)));
      expect(c.parkWays.on, isTrue);
      expect(c.nav!.offRoute, isFalse);
    });

    test('a second tap takes them away and leads to the goal; so does the end', () async {
      await start();
      await go([(2450, 0), (2600, 0), (2600, 60)]);
      expect(await c.parkWays.toggle(), isNull);
      expect((c.parkWays.on, c.parkWays.ways.length, c.parkWays.followed), (false, 0, null));
      expect(c.route!.points.last.latitude, closeTo(at(3000, 0).latitude, 1e-4));
      await c.parkWays.toggle();
      c.stopNavigation();
      expect(c.parkWays.on, isFalse);
    });

    test('nothing near: says so and is off', () async {
      ParkingFile.override = parkingBytes([]);
      StreetParkingFile.override = streetParkingBytes([]);
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
      c.startNavigation();
      expect(await c.parkWays.toggle(), ParkingTexts.none);
      expect(c.parkWays.on, isFalse);
    });

    for (final (size, scale, dark) in [
      (const Size(412, 915), 1.0, false),
      (const Size(412, 915), 1.0, true),
      (const Size(412, 915), 2.0, false),
      (const Size(915, 412), 1.0, false),
      (const Size(640, 360), 1.5, true),
    ]) {
      testWidgets('the screen $size x$scale dark $dark', (tester) async {
        final shots = Platform.environment['NAVI_SHOTS'];
        final channels = tester.binding.defaultBinaryMessenger;
        const sensors = 'dev.fluttercommunity.plus/sensors/';
        for (final name in ['method', 'accelerometer', 'user_accel', 'gyroscope', 'magnetometer', 'barometer']) {
          channels.setMockMethodCallHandler(MethodChannel('$sensors$name'), (_) async => null);
        }
        channels.setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'), (_) async => Directory.systemTemp.path);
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
            File('$shots/wege_${size.width.toInt()}_${scale}_${dark}_$name.png').writeAsBytesSync(b!.buffer.asUint8List());
          });
        }

        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: routeBlue, brightness: dark ? Brightness.dark : Brightness.light), fontFamily: 'Roboto'),
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: MapScreen(controller: c),
        ));
        await settle();
        await tester.runAsync(() async {
          c.applyPosition(at(0, 0));
          await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
          c.startNavigation();
          await go([(0, 0), (30, 0), (2450, 0)]);
        });
        await settle(30);
        await shot('0_vorher');
        await tester.runAsync(() async {
          await tester.tap(find.byType(ParkButton));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await settle(3);
        expect(c.parkWays.ways, hasLength(3));
        final signs = find.byType(ParkingSign);
        expect(signs, findsNWidgets(3));
        for (var i = 0; i < 3; i++) {
          expect((Offset.zero & size).contains(tester.getCenter(signs.at(i))), isTrue, reason: 'all are seen');
        }
        await shot('1_wege');
        final linden = c.parkWays.ways.firstWhere((w) => w.place.name == 'Lindenweg');
        await tester.tap(find.bySemanticsLabel(ParkingTexts.sign(linden.place)).first, warnIfMissed: false);
        await settle(5);
        if (find.text(ParkingTexts.lead).evaluate().isNotEmpty) {
          await shot('2_karte');
          expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(56));
          await tester.tap(find.byTooltip(Texts.close).last);
          await settle(5);
        }
        await tester.runAsync(() async => go([(2450, 0), (2600, 0), (2600, 60)]));
        c.recenter(); // the timer that does it runs in the real time here
        await settle();
        final banner = find.descendant(of: find.byType(ManeuverBanner), matching: find.byType(Material)).first;
        expect(tester.widget<Material>(banner).color, neutralGrey);
        expect(find.text(ParkingTexts.onWay), findsOneWidget);
        await shot('3_grau');
        await tester.runAsync(() async => tester.tap(find.byType(ParkButton)));
        await settle(3);
        expect(find.byType(ParkingSign), findsNothing);
        expect(tester.widget<Material>(banner).color, isNot(neutralGrey));
        c.stopNavigation();
        await settle(3);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 40));
      });
    }
  });
}

double distanceTo(LatLng a, LatLng b) => const Distance().as(LengthUnit.Centimeter, a, b) / 100;
