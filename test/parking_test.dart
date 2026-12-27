import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/parking_finder.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/parking.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/street_parking.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_parking.dart';
import 'package:navi/widgets/parking_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/pack_writer.dart';
import 'support/parking_writer.dart';
import 'support/wish_phone.dart';

final _town = [
  Parking(
    ParkingKind.underground,
    at(3000, 60),
    name: 'Am Markt',
    fee: ParkingFee.paid,
    hourCents: 200,
    dayCents: 1250,
  ),
  Parking(ParkingKind.multiStorey, at(3100, 100), name: 'Parkhaus Mitte', fee: ParkingFee.paid),
  Parking(ParkingKind.open, at(2900, -180)),
  Parking(ParkingKind.open, at(2910, -185)),
  Parking(ParkingKind.open, at(2500, 300), fee: ParkingFee.free, longest: const Duration(hours: 2)),
  Parking(ParkingKind.motorbike, at(3020, -40), fee: ParkingFee.free),
  Parking(ParkingKind.open, at(4700, 0), fee: ParkingFee.free),
];

void main() {
  test('the file: every place with what is known of it', () {
    final file = ParkingFile(parkingBytes(_town));
    final near = file.near(at(3000, 0), 1000);
    expect(near, hasLength(6), reason: 'one is too far');
    final p = near[1].$1;
    expect(
      (p.kind, p.name, p.hourCents, p.dayCents, p.fee),
      (ParkingKind.underground, 'Am Markt', 200, 1250, ParkingFee.paid),
    );
    expect(near[1].$2, closeTo(60, 1));
    expect(near.last.$1.longest, const Duration(hours: 2));
    expect(() => ParkingFile(Uint8List.fromList('no file at all'.codeUnits)), throwsFormatException);
  });

  test('three for a car, one of them free, none twice; a motorbike goes to its own first', () {
    final near = ParkingFile(parkingBytes(_town)).near(at(3000, 0), 2000);
    final car = ParkingFinder.pick(near, motorbike: false, count: 3);
    expect([for (final o in car) ParkingTexts.name(o.place)], ['Am Markt', 'Parkhaus Mitte', 'Parkplatz']);
    expect(car.last.place.fee, ParkingFee.free, reason: 'in place of the one whose price is not known');
    expect(car.first.walk, closeTo(78, 2));
    final bike = ParkingFinder.pick(near, motorbike: true, count: 3);
    expect(bike.first.place.kind, ParkingKind.motorbike);
    expect(bike.skip(1).every((o) => o.place.kind == ParkingKind.open), isTrue);
    expect(ParkingFinder.pick(const [], motorbike: false, count: 3), isEmpty);
  });

  test('the button: for motor vehicles, from a kilometre on, the faster the earlier', () {
    bool offers(double left, [double speed = 14, TravelMode mode = TravelMode.car]) =>
        offersParking(mode: mode, remaining: left, speed: speed);
    expect(offers(1001), isFalse);
    expect(offers(1000), isTrue);
    expect(offers(0), isTrue);
    expect(offers(2000, 50), isTrue);
    expect(offers(100, 1, TravelMode.foot), isFalse);
    expect(offers(100, 1, TravelMode.motorbike), isTrue);
  });

  test('texts: free only if the map says so', () {
    expect(
      [for (final p in _town.take(5)) ParkingTexts.price(p)],
      [
        '2,00 € je Stunde · 12,50 € je Tag',
        'kostenpflichtig',
        'Preis unbekannt',
        'Preis unbekannt',
        'kostenlos · höchstens 2 Std.',
      ],
    );
    expect(ParkingTexts.under(_town.first, 78), 'Tiefgarage · 80 m zu Fuß');
    expect(ParkingTexts.under(_town[1], 250), '250 m zu Fuß', reason: 'the name says it');
    expect(
      ParkingTexts.semantics(1, _town.first, 78),
      '1: Am Markt, Tiefgarage, 80 m zu Fuß, 2,00 € je Stunde, 12,50 € je Tag',
    );
    expect(parseVoiceCommand(ParkingTexts.spoken), isNull, reason: 'Navi must not obey itself');
  });

  group('leads there', () {
    late Directory tmp;
    late NaviController c;
    late TestVoice voice;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ParkingFile.override = parkingBytes(_town);
      StreetParkingFile.override = streetParkingBytes([]);
      tmp = Directory.systemTemp.createTempSync('navi_park');
      writePack('${tmp.path}/a.pack', const [
        TestWay(1, [(0, 0), (2500, 0), (3000, 0), (3600, 0)], tags: {'highway': 'primary'}),
        TestWay(2, [(2500, 0), (2500, 300)], tags: {'highway': 'residential'}),
        TestWay(3, [(3000, 0), (3000, 60)], tags: {'highway': 'residential'}),
      ]);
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
      c.dispose();
      tmp.deleteSync(recursive: true);
    });

    Future<void> drive() async {
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
      c.startNavigation();
    }

    test('on the drive, and from there to another one near the first goal', () async {
      await drive();
      c.applyPosition(at(2200, 0), speed: 10, heading: 0);
      final finder = c.plan.parking;
      await finder.show();
      expect(finder.offers, hasLength(3));
      final free = finder.offers.last.place;
      expect(await finder.leadTo(free, driving: true, heading: 0), isNull);
      expect(c.navigating, isTrue);
      expect(c.dest!.location, free.at);
      expect(c.nav!.remainingDistance, closeTo(600, 60));
      expect(voice.said, contains(ParkingTexts.spoken));
      await finder.show();
      expect(finder.goal!.name, 'Rathaus', reason: 'the car park was full: it looks at the goal again');
      expect(finder.offers.first.place.name, 'Am Markt');
    });

    test('after arriving the drive goes on', () async {
      await drive();
      for (var i = 0; i < 4; i++) {
        c.applyPosition(at(2990 + i * 3, 0), speed: 3, heading: 0, time: DateTime(2026, 1, 1, 12, 0, i));
      }
      expect(c.nav!.arrived, isTrue);
      expect(ParkButton.shown(c), isTrue);
      await c.plan.parking.show();
      expect(await c.plan.parking.leadTo(_town.first, driving: true, heading: 0), isNull);
      expect(c.navigating, isTrue);
      expect(c.nav!.arrived, isFalse);
      expect(c.session.arrivalHandled, isFalse);
    });

    test('one place beside the road is in the list, too', () async {
      StreetParkingFile.override = streetParkingBytes([
        for (final e in [100, 200]) street('Weg $e', at(3000, e), at(3000, e + 60)),
      ]);
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
      await c.plan.parking.show(count: 5);
      expect(
        [
          for (final o in c.plan.parking.offers)
            if (o.place.kind == ParkingKind.street) o.place.name,
        ],
        ['Weg 100'],
      );
    });

    test('before the start the car park becomes the goal', () async {
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
      await c.plan.parking.show();
      await c.plan.parking.leadTo(_town.first, driving: false);
      expect(c.navigating, isFalse);
      expect(c.dest!.name, 'Am Markt');
      expect(c.route!.points.last.latitude, closeTo(at(3000, 60).latitude, 0.0005));
    });

    for (final (size, scale, dark) in [
      (const Size(411, 915), 1.0, false),
      (const Size(411, 915), 1.0, true),
      (const Size(360, 640), 2.0, false),
      (const Size(800, 360), 1.0, false),
      (const Size(640, 360), 1.5, true),
    ]) {
      testWidgets('list $size x$scale dark $dark: fits, chooses, goes by itself', (tester) async {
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
        await tester.runAsync(() async {
          await drive();
          c.applyPosition(at(2200, 0), speed: 10, heading: 0);
        });
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
              fontFamily: shots == null ? null : 'Roboto',
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) =>
                      TextButton(onPressed: () => showParking(context, c), child: const Text('Liste')),
                ),
              ),
            ),
          ),
        );
        Future<void> open() async {
          await tester.tap(find.text('Liste'));
          await tester.pumpAndSettle();
        }

        await open();
        expect(tester.takeException(), isNull);
        expect(find.text('Am Markt'), findsOneWidget);
        if (shots != null) {
          await tester.runAsync(() async {
            final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(
              Offset.zero & size,
            );
            final b = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$shots/parken_${size.width.toInt()}_${scale}_$dark.png').writeAsBytesSync(b!.buffer.asUint8List());
          });
        }
        await tester.tap(find.byIcon(Icons.two_wheeler).first);
        await tester.pumpAndSettle();
        expect(find.text('Motorradparkplatz'), findsOneWidget);
        await tester.pump(const Duration(seconds: 16));
        await tester.pumpAndSettle();
        expect(find.byType(ParkingList), findsNothing);
        expect(c.plan.parking.offers, isEmpty);
        await open();
        await tester.runAsync(() async {
          await tester.tap(find.text('Am Markt'));
          await tester.pump(const Duration(milliseconds: 300));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        expect(c.dest!.name, 'Am Markt');
        await tester.runAsync(() async => c.stopNavigation());
        await tester.pump(const Duration(seconds: 30));
        await tester.pumpWidget(const SizedBox());
      });
    }
  });
}
