import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/widgets/detour_notice.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/logic/limit_actions.dart';
import 'package:navi/logic/limit_ranking.dart';
import 'package:navi/widgets/limit_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

Widget _app(NaviController c, {bool landscape = false, Size size = const Size(412, 915)}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Scaffold(
          body: Stack(children: [
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                    width: landscape ? 420 : 340,
                    child: DriveActionBar(controller: c, landscape: landscape)),
              ),
            ),
            Align(alignment: Alignment.topCenter, child: DetourNotice(controller: c)),
          ]),
        ),
      ),
    );


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(
          client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Future<void> navigate(WidgetTester tester) async {
    await tester.runAsync(() async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
      c.applyPosition(const LatLng(50.001, 10.0), speed: 14, accuracy: 5, heading: 0);
    });
  }

  group('LimitRanking', () {
    test('without counts: ascending, lifting last', () {
      final r = LimitRanking();
      expect(r.order, [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 0]);
    });

    test('the most picked come first; ties stay ascending; counts survive a restart', () async {
      final r = LimitRanking();
      for (final v in [50, 50, 50, 130, 130, 0, 30]) {
        r.count(v);
      }
      await Future<void>.delayed(Duration.zero);
      expect(r.order.take(5), [50, 130, 30, 0, 10]);
      final again = LimitRanking();
      await again.load();
      expect(again.order.take(3), [50, 130, 30]);
    });

    test('the order is frozen for the drive: counting does not move a button', () async {
      final r = LimitRanking();
      await r.beginDrive();
      final before = r.order;
      for (var i = 0; i < 5; i++) {
        r.count(130);
      }
      expect(r.order, before);
      expect(r.countOf(130), 5);
      await r.beginDrive();
      expect(r.order.first, 130);
    });

    test('values that cannot be picked are not counted', () {
      final r = LimitRanking()..count(55);
      expect(r.countOf(55), 0);
    });
  });

  group('LimitActions', () {
    testWidgets('a limit by voice stays on when said twice; the picker toggles', (tester) async {
      await navigate(tester);
      final a = LimitActions(c);
      expect(a.setLimit(50, toggle: false), isTrue);
      expect(a.setLimit(50, toggle: false), isTrue);
      expect(c.limits.own.sign, 50);
      a.setLimit(50);
      expect(c.limits.own.active, isFalse);
    });

    testWidgets('roadworks keep their limit when the same value is picked while it blinks', (tester) async {
      await navigate(tester);
      final a = LimitActions(c);
      a.setLimit(50);
      // the map now says something else: the own sign blinks
      c.limits.own.observe(const SpeedLimit.kmh(30));
      c.limits.own.observe(const SpeedLimit.kmh(70));
      expect(c.limits.own.blinking, isTrue);
      expect(a.setRoadworks(50), isTrue);
      expect(c.limits.own.blinking, isFalse, reason: 'the pick keeps the own value for good');
      expect(c.reports.openRoadworks!.kmh, 50);
    });

    testWidgets('the mark is made even if the own limit cannot be set', (tester) async {
      await navigate(tester);
      c.limits.stop(); // limits not loaded: tapSign does nothing
      expect(LimitActions(c).setRoadworks(60), isTrue);
      expect(c.reports.openRoadworks!.kmh, 60);
    });

    testWidgets('roadworks without a number, a change, and the end', (tester) async {
      await navigate(tester);
      final a = LimitActions(c);
      expect(a.startRoadworks(), isTrue);
      expect(c.reports.openRoadworks!.kmh, isNull);
      expect(c.limits.own.active, isFalse);
      a.setRoadworks(70);
      expect(c.reports.openRoadworks!.kmh, 70);
      expect(a.endRoadworks(), isTrue);
      expect(c.reports.openRoadworks, isNull);
      expect(a.endRoadworks(), isFalse);
    });
  });

  group('the picker on the screen', () {
    testWidgets('a button right after a pick works: no barrier is left behind', (tester) async {
      await navigate(tester);
      await tester.pumpWidget(_app(c));
      await tester.tap(find.byKey(const ValueKey('action-speed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pick-sign-50')));
      await tester.pump(const Duration(milliseconds: 20)); // no waiting for an animation
      await tester.tap(find.byKey(const ValueKey('action-roadworks')));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(LimitPicker), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pick-sign-50')));
      await tester.pump();
      expect(c.reports.openRoadworks?.kmh, 50);
    });

    testWidgets('a pick is counted and the next drive shows it first', (tester) async {
      await navigate(tester);
      await tester.pumpWidget(_app(c));
      await tester.tap(find.byKey(const ValueKey('action-speed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pick-sign-40')));
      await tester.pumpAndSettle();
      expect(c.limitRanking.countOf(40), 1);
      await tester.runAsync(c.limitRanking.beginDrive);
      expect(c.limitRanking.order.first, 40);
    });

    for (final size in [const Size(360, 760), const Size(760, 360), const Size(360, 640)]) {
      testWidgets('buttons are at least 56 x 96 dp (76 wide upright, in one row), cells 64 dp at $size, the grid needs no scrolling', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await navigate(tester);
        await tester.pumpWidget(_app(c, landscape: size.width > size.height, size: size));
        for (final key in ['speed', 'roadworks', 'closure', 'jam']) {
          final r = tester.getSize(find.byKey(ValueKey('action-$key')));
          expect(r.width, greaterThanOrEqualTo(size.width > size.height ? 96 : 76), reason: '$key at $size');
          expect(r.height, greaterThanOrEqualTo(56), reason: '$key at $size');
        }
        await tester.tap(find.byKey(const ValueKey('action-speed')));
        await tester.pumpAndSettle();
        for (final v in [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 0]) {
          final r = tester.getSize(find.byKey(ValueKey('pick-sign-$v')));
          expect(r.width, greaterThanOrEqualTo(64), reason: '$v at $size');
          expect(r.height, greaterThanOrEqualTo(64), reason: '$v at $size');
          expect(tester.getRect(find.byKey(ValueKey('pick-sign-$v'))).bottom, lessThanOrEqualTo(size.height));
        }
        expect(tester.getSize(find.byKey(const ValueKey('pick-cancel'))).height, 56);
      });
    }

    testWidgets('in microphone mode the buttons only show what to say and do not react', (tester) async {
      await navigate(tester);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: DriveActionBar(controller: c, landscape: false, voiceMode: true))));
      expect(find.text('Sag: Limit 50'), findsOneWidget);
      expect(find.text('Sag: Stau'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('action-speed')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(LimitPicker), findsNothing);
    });

    testWidgets('in microphone mode the landscape button says the short "Sag: Limit 50", no symbol', (tester) async {
      await navigate(tester);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: DriveActionBar(controller: c, landscape: true, voiceMode: true))));
      expect(find.text('Sag: Limit 50'), findsOneWidget);
      expect(find.text('Sag: Tempolimit 50'), findsNothing);
      expect(find.byIcon(Icons.speed), findsNothing);
    });
  });
}
