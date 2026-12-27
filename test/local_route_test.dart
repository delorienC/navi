import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/block_report.dart';
import 'package:navi/logic/destination_planner.dart';
import 'package:navi/logic/detour.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/return_route.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_local_route.dart';
import 'package:navi/texts_road_data.dart';
import 'package:navi/texts_offline.dart';
import 'package:navi/widgets/detour_notice.dart';
import 'package:navi/widgets/destination_sheet.dart';
import 'package:navi/widgets/legend_sheet.dart';
import 'package:navi/widgets/status_strips.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/memory_dir.dart';
import 'support/pack_writer.dart';

/// Answers without the file and without an isolate.
class _Phone extends OfflineRouter {
  final String file;
  int asked = 0;
  _Phone(this.file) : super(() async => [file]);

  @override
  Future<LocalAnswer> route(
    LatLng from,
    LatLng to, {
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
    double? startBearing,
    int bearingRange = 60,
  }) async {
    asked++;
    return OfflineRouter.calculate([file], [from, ...via, to], startBearing, bearingRange, avoid: avoid);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late _Phone phone;
  late MemoryDir dir;
  final noNet = MockClient((_) async => throw const SocketException('no network'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('navi_local');
    writePack('${tmp.path}/a.pack', const [
      TestWay(1, [(0, 0), (1000, 0)]),
      TestWay(2, [(1000, 0), (2000, 0)]),
    ]);
    phone = _Phone('${tmp.path}/a.pack');
    dir = MemoryDir();
    ReturnRoutes.overrideDir = dir;
    DestinationPlanner.retryDelay = (s) => const Duration(hours: 1);
  });
  tearDown(() {
    tmp.deleteSync(recursive: true);
    ReturnRoutes.overrideDir = null;
    DestinationPlanner.retryDelay = (s) => Duration(seconds: s);
  });

  RoutingService service(http.Client client, {Duration patience = const Duration(seconds: 4)}) =>
      RoutingService(client: client, localRouter: phone, patience: patience);

  test('without network the phone calculates the route', () async {
    final routes = await service(noNet).route(at(0, 0), at(2000, 0));
    expect(routes.single.offline, isTrue);
    expect(routes.single.distance, closeTo(2000, 5));
  });

  test('a server that is silent or broken is not waited for', () async {
    final silent = MockClient((_) => Completer<http.Response>().future);
    final slow = await service(
      silent,
      patience: const Duration(milliseconds: 20),
    ).route(at(0, 0), at(2000, 0)).timeout(const Duration(seconds: 2));
    expect(slow.single.offline, isTrue);
    for (final status in [500, 429]) {
      final broken = MockClient((_) async => http.Response('', status));
      expect((await service(broken).route(at(0, 0), at(2000, 0))).single.offline, isTrue);
    }
  });

  test('a server that answers is taken, and its refusal stands', () async {
    final fine = MockClient((_) async => jsonResponse(osrmNorth()));
    expect((await service(fine).route(at(0, 0), at(2000, 0))).single.offline, isFalse);
    final refusing = MockClient((_) async => http.Response('', 400));
    await expectLater(service(refusing).route(at(0, 0), at(2000, 0)), throwsA(isA<RoutingException>()));
    expect(phone.asked, 0);
  });

  test('where the phone cannot, the old failure comes with the reason', () async {
    Matcher failure(String note) => throwsA(
      isA<RoutingException>().having((e) => e.unreachable, 'unreachable', isTrue).having((e) => e.note, 'note', note),
    );
    await expectLater(service(noNet).route(at(0, 0), const LatLng(52, 13)), failure(RoadDataTexts.notOnPhone));
    await expectLater(
      service(noNet).route(at(0, 0), at(2000, 0), mode: TravelMode.bike),
      failure(LocalRouteTexts.onlyCar),
    );
    await expectLater(service(noNet).route(at(0, 0), at(-4000, -3000)), failure(LocalRouteTexts.failed));
    final slow = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 60));
      return jsonResponse(osrmNorth());
    });
    final late = await service(slow, patience: const Duration(milliseconds: 5)).route(at(0, 0), const LatLng(52, 13));
    expect(late.single.offline, isFalse); // outside the file the server is waited for
  });

  test('the spoken text holds no command', () {
    expect(parseVoiceCommand(LocalRouteTexts.spoken), isNull);
    expect(parseVoiceCommand(LocalRouteTexts.noWayRoundSpoken), isNull);
  });

  group('in the app', () {
    late NaviController c;
    late TestVoice voice;
    setUp(() {
      voice = TestVoice();
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        router: service(noNet),
        storage: StorageService(),
        voice: voice,
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );
    });

    Future<void> choose(LatLng goal) async {
      c.applyPosition(at(0, 0));
      await c.selectPlace(Place(name: 'Ziel', subtitle: '', location: goal));
    }

    testWidgets('says once that the phone calculated, and shows it', (tester) async {
      await tester.runAsync(() => choose(at(2000, 0)));
      expect(c.route!.offline, isTrue);
      expect(c.waitingForNet, isFalse);
      expect(voice.said.where((t) => t == LocalRouteTexts.spoken), hasLength(1));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DestinationSheet(controller: c, onSaved: (_) {}, onShowStep: (_) {}),
          ),
        ),
      );
      expect(find.text(LocalRouteTexts.banner), findsOneWidget);
      expect(find.text(LocalRouteTexts.detail), findsOneWidget);
      expect(find.byIcon(Icons.smartphone), findsOneWidget);

      await tester.runAsync(() async {
        c.startNavigation();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatusStrips(controller: c, onOpen: (_) {}),
          ),
        ),
      );
      expect(find.text(LocalRouteTexts.banner), findsOneWidget);
      expect(find.byIcon(Icons.smartphone), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pump();
      expect(find.text(LocalRouteTexts.banner), findsNothing, reason: 'it stood there the whole drive');
      expect(c.engine!.route.offline, isTrue);
      expect(dir.files, isEmpty, reason: 'a route of the phone is not saved as the way back');
      await tester.runAsync(() async => c.stopNavigation());
      c.dispose();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('after leaving the route the strip says that a new one stands', (tester) async {
      await tester.runAsync(() async {
        await choose(at(2000, 0));
        c.startNavigation();
        for (var i = 0; i < 30 && !c.session.rerouted; i++) {
          c.applyPosition(at(500, 300), speed: 10, heading: 90, time: DateTime(2026, 1, 1, 12, 0, i * 5));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
      expect(c.session.rerouted, isTrue);
      expect(c.engine!.route.offline, isTrue);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatusStrips(controller: c, onOpen: (_) {}),
          ),
        ),
      );
      expect(find.bySemanticsLabel(LocalRouteTexts.reroutedSemantics), findsOneWidget);
      semantics.dispose();
      await tester.runAsync(() async => c.stopNavigation());
      c.dispose();
      await tester.pumpWidget(const SizedBox());
    });

    /// Drives off the route until a new one is there.
    Future<void> leave() async {
      for (var i = 0; i < 30 && !c.session.rerouted; i++) {
        c.applyPosition(at(500, 300), speed: 10, heading: 90, time: DateTime(2026, 1, 1, 12, 0, i * 5));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    testWidgets('"Sperre" without network takes the way round it', (tester) async {
      writePack(phone.file, const [
        TestWay(1, [(0, 0), (150, 0)]),
        TestWay(2, [(150, 0), (1000, 0)]),
        TestWay(3, [(150, 0), (150, 400), (1000, 400), (1000, 0)]),
        TestWay(4, [(1000, 0), (2000, 0)]),
      ]);
      await tester.runAsync(() async {
        await choose(at(2000, 0));
        c.startNavigation();
        c.applyPosition(at(0, 0), speed: 10, heading: 0);
        await c.reporter.reportBlock(ReportKind.closure);
      });
      expect(c.reporter.notice!.outcome, BlockOutcome.rerouted);
      expect(passesNear(c.engine!.route, c.reports.blockedPoints.single), isFalse);
      await tester.runAsync(() async => c.stopNavigation());
      c.dispose();
    });

    testWidgets('"Sperre" without another way says so, the old route stays', (tester) async {
      await tester.runAsync(() async {
        await choose(at(2000, 0));
        c.startNavigation();
        c.applyPosition(at(0, 0), speed: 10, heading: 0);
        await c.reporter.reportBlock(ReportKind.jam);
      });
      expect(c.reporter.notice!.outcome, BlockOutcome.noDetour);
      await tester.runAsync(() async => c.stopNavigation());
      c.dispose();
    });

    testWidgets('a new route after leaving keeps clear of the block', (tester) async {
      writePack(phone.file, const [
        TestWay(1, [(0, 0), (500, 0)]),
        TestWay(2, [(500, 0), (1500, 0)]),
        TestWay(3, [(1500, 0), (2000, 0)]),
        TestWay(4, [(500, 0), (500, 300), (500, 600)]),
        TestWay(5, [(500, 600), (1500, 600), (1500, 0)]),
      ]);
      await tester.runAsync(() async {
        await choose(at(2000, 0));
        c.startNavigation();
        c.reports.add(ReportKind.closure, at(1000, 0));
        await leave();
      });
      expect(c.session.rerouted, isTrue);
      expect(passesNear(c.engine!.route, at(1000, 0)), isFalse);
      expect(c.reporter.notice, isNull);
      await tester.runAsync(() async => c.stopNavigation());
      c.dispose();
    });

    testWidgets('a new route that must lead past the block tells the driver', (tester) async {
      writePack(phone.file, const [
        TestWay(1, [(0, 0), (500, 0)]),
        TestWay(2, [(500, 0), (2000, 0)]),
        TestWay(3, [(500, 0), (500, 600)]),
      ]);
      await tester.runAsync(() async {
        await choose(at(2000, 0));
        c.startNavigation();
        c.reports.add(ReportKind.closure, at(1000, 0));
        await leave();
      });
      expect(c.reporter.notice!.outcome, BlockOutcome.noWayRound);
      expect(voice.said, contains(LocalRouteTexts.noWayRoundSpoken));
      expect(voice.said, isNot(contains(OfflineTexts.reroutedSpoken)));
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                StatusStrips(controller: c, onOpen: (_) {}),
                DetourNotice(controller: c),
              ],
            ),
          ),
        ),
      );
      expect(find.text(LocalRouteTexts.noWayRound), findsOneWidget);
      expect(find.text(LocalRouteTexts.banner), findsNothing); // one strip at a time, this one matters more
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(LocalRouteTexts.noWayRoundSemantics))), findsOneWidget);
      semantics.dispose();
      await tester.runAsync(() async => c.stopNavigation());
      c.dispose();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('outside the file it waits for the network and says why', (tester) async {
      await tester.runAsync(() => choose(const LatLng(52, 13)));
      expect(c.waitingForNet, isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DestinationSheet(controller: c, onSaved: (_) {}, onShowStep: (_) {}),
          ),
        ),
      );
      expect(find.text(RoadDataTexts.notOnPhone), findsOneWidget);
      c.dispose();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the legend explains the little phone', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) =>
                TextButton(onPressed: () => showLegend(ctx, trafficUnavailable: false), child: const Text('open')),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(LocalRouteTexts.legend), findsOneWidget);
      c.dispose();
    });
  });
}
