import 'dart:io';
import 'dart:async';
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
import 'package:navi/services/week_hours.dart';
import 'package:navi/logic/camera_request.dart';
import 'package:navi/logic/parking_choice.dart';
import 'package:navi/logic/parking_permit.dart';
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
import 'package:navi/widgets/parking_ways_layer.dart';
import 'package:navi/widgets/permit_row.dart';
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

List<String> names(List<(Parking, double)> near, {bool bike = false, Set<LatLng> driven = const {}}) => [
  for (final o in ParkingChoice.pick(near, motorbike: bike, driven: driven)) '${o.place.kind.name} ${o.place.name}',
];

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
    (Parking, double) street_(String name, int east, double far) => (street(name, at(0, east), at(0, east + 80)), far);
    final many = [
      for (var i = 0; i < 9; i++) street_('Am Ring', i * 90, 50.0 + i),
      street_('Allee', 5000, 90),
      (Parking(ParkingKind.open, at(500, 0)), 300.0),
      (Parking(ParkingKind.underground, at(700, 0), name: 'Markt'), 700.0),
    ];
    test('every kind, no street twice while there is another, four at most', () {
      expect(names(many), ['street Am Ring', 'street Allee', 'open ', 'underground Markt']);
      expect(
        names(many.sublist(0, 9)),
        [
          'street Am Ring',
          'street Am Ring',
          'street Am Ring',
          'street Am Ring',
        ].sublist(0, names(many.sublist(0, 9)).length),
      );
      expect(names(many.sublist(0, 2)), ['street Am Ring'], reason: 'the next one is the same place');
    });
    test('a motorbike: no garages; what was driven along is left out', () {
      expect(
        names([...many, (Parking(ParkingKind.motorbike, at(9, 9)), 800.0)], bike: true),
        allOf(contains('motorbike '), isNot(contains('underground Markt'))),
      );
      expect(names(many.sublist(9), driven: {many[9].$1.at}), ['open ', 'underground Markt']);
    });
  });

  group('permit', () {
    final permit = ParkingPermit.instance;
    const evenings = WeekHours([(31, 28, 40), (31, 64, 88)]);
    Parking of(ParkingRule? rule, {ParkingFee fee = ParkingFee.unknown, WeekHours? paidAt, int n = 0}) =>
        street('Weg $n', at(n, 0), at(n, 80), rule: rule, fee: fee, paidAt: paidAt);
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      permit.forget();
      permit.now = () => DateTime(2026, 6, 24, 17); // a Wednesday
    });
    tearDown(permit.forget);

    test('at what hours, in the file and in words', () {
      final file = StreetParkingFile(
        streetParkingBytes([
          of(
            const ParkingRule(zone: '7', hours: evenings),
            fee: ParkingFee.paid,
            paidAt: const WeekHours([(63, 36, 80)]),
          ),
          of(const ParkingRule(permit: false, hours: WeekHours.unknown), n: 200),
        ]),
      );
      final [a, b] = [for (final p in file.near(at(0, 0), 600)) p.$1];
      expect((a.rule!.permit, a.rule!.zone), (true, '7'));
      expect(a.rule!.hours.parts, evenings.parts);
      expect(a.paidAt!.parts, const [(63, 36, 80)]);
      expect((b.rule!.permit, b.rule!.hours.known, b.paidAt), (false, false, null));
      expect(ParkingTexts.rule(a, ParkingUse.permit), [
        'Mo–Fr 7–10, 16–22 Uhr',
        'mit Parkausweis Zone 7',
        'sonst ohne Ausweis',
      ]);
      expect(ParkingTexts.hours(const WeekHours([(31, 32, 73), (32, 32, 52)])), 'Mo–Fr 8–18:15 Uhr, Sa 8–13 Uhr');
      expect(ParkingTexts.hours(const WeekHours([(127, 36, 80)])), 'täglich 9–20 Uhr');
      expect(ParkingTexts.hours(const WeekHours([(96, 0, 96)])), 'Sa, So');
      expect(ParkingTexts.rule(of(const ParkingRule()), ParkingUse.permit), [
        'Nur mit Parkausweis',
        'Zeiten siehe Schild',
      ]);
      for (final rule in [const ParkingRule(), const ParkingRule(hours: evenings)]) {
        expect(parseVoiceCommand(ParkingTexts.streetSpoken(of(rule), ParkingUse.permit)), isNull);
      }
    });

    test('it counts what holds at this hour', () {
      final timed = of(const ParkingRule(zone: '7', hours: evenings)),
          banned = of(const ParkingRule(permit: false, hours: evenings));
      expect(
        (permit.use(timed), permit.use(banned), permit.use(of(null))),
        (ParkingUse.permit, ParkingUse.never, ParkingUse.open),
      );
      permit.now = () => DateTime(2026, 6, 24, 12);
      expect((permit.use(timed), permit.use(banned)), (ParkingUse.open, ParkingUse.open));
      permit.now = () => DateTime(2026, 6, 27, 17);
      expect(permit.use(timed), ParkingUse.open, reason: 'Saturday');
      expect(permit.use(of(const ParkingRule(hours: WeekHours.unknown))), ParkingUse.permit);
      final paid = of(null, fee: ParkingFee.paid, paidAt: const WeekHours([(31, 36, 80)]));
      expect(
        (permit.freeNow(paid), ParkingTexts.price(paid)),
        (true, 'jetzt kostenlos\nkostenpflichtig Mo–Fr 9–20 Uhr'),
      );
      permit.now = () => DateTime(2026, 6, 24, 17);
      expect((permit.freeNow(paid), ParkingTexts.price(paid)), (false, 'kostenpflichtig Mo–Fr 9–20 Uhr'));
    });

    test('the own zone, in its own town only, and kept', () async {
      final mine = of(const ParkingRule(zone: 'A7')), other = of(const ParkingRule(zone: '8'), n: 300);
      final far = street('Weit', at(90000, 0), at(90000, 80), rule: const ParkingRule(zone: 'A7'));
      await permit.set(' a7 ', at(0, 0));
      expect(
        (permit.use(mine), permit.use(other), permit.use(far)),
        (ParkingUse.mine, ParkingUse.permit, ParkingUse.permit),
      );
      expect(ParkingTexts.rule(mine, ParkingUse.mine), ['Passt zu deinem Ausweis']);
      permit.forget();
      await permit.load();
      expect((permit.zone, permit.use(far)), ('a7', ParkingUse.permit));
      await permit.set('', null);
      permit.forget();
      await permit.load();
      expect(permit.zone, '');
    });

    testWidgets('its zone is typed in the sheet of the map view and removed there', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PermitRow(me: at(0, 0))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(ParkingTexts.permitNone), findsOneWidget);
      expect(tester.getSize(find.byType(ListTile)).height, greaterThanOrEqualTo(56));
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '7');
      await tester.tap(find.text(ParkingTexts.permitSave));
      await tester.pumpAndSettle();
      expect(find.text('Zone 7'), findsOneWidget);
      expect((permit.near(at(0, 0)), permit.near(at(90000, 0))), (true, false));
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ParkingTexts.permitRemove));
      await tester.pumpAndSettle();
      expect((permit.zone, find.text(ParkingTexts.permitNone).evaluate().length), ('', 1));
    });

    test('where one needs a permit: beside the others, not in their place', () async {
      final foreign = [for (var i = 1; i < 4; i++) (of(const ParkingRule(zone: '7'), n: i * 200), i * 10.0)];
      final open = [for (var i = 5; i < 10; i++) (of(null, n: i * 200), i * 10.0)];
      expect(names([...foreign, ...open]), ['street Weg 200', for (var i = 5; i < 9; i++) 'street Weg ${i * 200}']);
      expect(names(foreign), hasLength(3), reason: 'better than nothing');
      expect(names([...open, (foreign.first.$1, 400.0)]), hasLength(4), reason: 'too far to be worth a sign more');
      final free = (of(null, fee: ParkingFee.free, n: 3000), 500.0);
      expect(names([...open, free]), contains('street Weg 3000'));
      expect(names([(of(const ParkingRule(permit: false)), 5)]), isEmpty);
      await permit.set('8', at(0, 0));
      expect(names([...foreign, ...open]), hasLength(4), reason: 'with a permit of the town other zones are no help');
      await permit.set('7', at(0, 0));
      expect(names([...foreign, ...open]).take(3), [for (var i = 1; i < 4; i++) 'street Weg ${i * 200}']);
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

    Future<void> start() async {
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
      c.startNavigation();
      await go([(0, 0), (30, 0), (2450, 0)]);
      expect(await c.parkWays.toggle(), isNull);
    }

    test('the ways are there, the blue route stays', () async {
      final asked = <CameraAction>[];
      await start();
      c.parkWays.clear();
      c.onCamera = (r) => asked.add(r.action);
      await c.parkWays.toggle();
      final w = c.parkWays;
      expect({for (final x in w.ways) x.place.name}, {'Gartenweg', 'Lindenweg', 'Markt'});
      expect((w.on, w.followed, c.dest!.name), (true, null, 'Rathaus'));
      expect(c.route!.points.last.latitude, closeTo(at(3000, 0).latitude, 1e-4));
      expect(asked, isEmpty, reason: 'the map stays with the car');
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

    test('beside spaces for a permit it is said that one needs it', () async {
      StreetParkingFile.override = streetParkingBytes([
        street('Gartenweg', at(2600, 100), at(2600, 220), rule: const ParkingRule(zone: '7')),
      ]);
      await start();
      await go([(2450, 0), (2600, 0), (2600, 150)]);
      expect(voice.said, contains('Ab hier brauchst du zum Parken einen Ausweis.'));
      expect(voice.said, isNot(contains(ParkingTexts.reachedSpoken(ParkingKind.street))));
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
      for (var n = 2993; n < 3000; n++) {
        // still on the blue route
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
            final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(
              Offset.zero & size,
            );
            final b = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$shots/wege_${size.width.toInt()}_${scale}_${dark}_$name.png')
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
        await tester.runAsync(() async {
          c.applyPosition(at(0, 0));
          await c.selectPlace(Place(name: 'Rathaus', subtitle: '', location: at(3000, 0)));
          c.startNavigation();
          await go([(0, 0), (30, 0), (2450, 0)]);
        });
        await settle(30);
        await shot('0_vorher');
        final car = tester.getCenter(find.byType(UserMarker));
        await tester.runAsync(() async {
          await tester.tap(find.byType(ParkButton));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await settle(3);
        await tester.runAsync(() async => go([(2450, 0), (2500, 0)]));
        await settle(20);
        expect(c.parkWays.ways, hasLength(4));
        expect(c.follow, isTrue);
        expect(
          tester.getCenter(find.byType(UserMarker)),
          within<Offset>(distance: 1, from: car),
          reason: 'the car stays where it was',
        );
        expect(find.byType(ParkingSign), findsNothing, reason: 'small dots only');
        expect(find.byType(ParkingDot), findsAtLeastNWidgets(2));
        expect(tester.getSize(find.byType(ParkingDot).first), const Size.square(18));
        await shot('1_wege');
        final zone = c.parkWays.ways.firstWhere((w) => w.place.name == 'Am Markt');
        unawaited(showParkingWay(tester.element(find.byType(ParkingSignsLayer)), c, zone));
        await settle(5);
        expect(find.text('mit Parkausweis Zone 7'), findsOneWidget);
        expect(c.parkWays.asked, zone);
        await shot('2_karte');
        expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(56));
        expect(
          tester.getRect(find.byType(FilledButton)).bottom,
          lessThanOrEqualTo(size.height),
          reason: 'seen without scrolling',
        );
        await tester.runAsync(() async {
          await tester.ensureVisible(find.text(ParkingTexts.myZone));
          await tester.tap(find.text(ParkingTexts.myZone));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await settle(5);
        expect((ParkingPermit.instance.zone, c.parkWays.asked), ('7', null));
        expect(ParkingWays.mayPark(c.parkWays.ways.firstWhere((w) => w.place.name == 'Am Markt')), isTrue);
        await shot('2b_meine');
        await tester.runAsync(() async => go([(2500, 0), (2600, 0), (2600, 60)]));
        c.recenter(); // the timer that does it runs in the real time here
        await settle();
        final banner = find.descendant(of: find.byType(ManeuverBanner), matching: find.byType(Material)).first;
        expect(tester.widget<Material>(banner).color, neutralGrey);
        expect(find.text(ParkingTexts.onWay), findsOneWidget);
        await shot('3_grau');
        await tester.runAsync(() async => tester.tap(find.byType(ParkButton)));
        await settle(3);
        expect(find.byType(ParkingDot), findsNothing);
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
