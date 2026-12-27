import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/detour_notice.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/widgets/limit_picker.dart';
import 'package:navi/widgets/report_marker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

Widget _app(NaviController c, {bool landscape = false, Size size = const Size(412, 915)}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(size: size),
    child: Scaffold(
      body: Stack(
        children: [
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: landscape ? 300 : 340,
                child: DriveActionBar(controller: c, landscape: landscape),
              ),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: DetourNotice(controller: c),
          ),
        ],
      ),
    ),
  ),
);

Finder _inPicker(String text) => find.descendant(of: find.byType(LimitPicker), matching: find.text(text));

/// The strip must stay a strip, not fill its parent.
Rect box0(WidgetTester t) => t.getRect(find.byKey(const ValueKey('detour-notice')));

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
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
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

  testWidgets('four buttons, each with its name', (tester) async {
    await tester.pumpWidget(_app(c));
    for (final name in [Texts.actionSpeedLimit, Texts.actionRoadworks, Texts.actionClosure, Texts.actionJam]) {
      expect(find.text(name), findsOneWidget);
    }
    // 412 x 915 dp: one row of 64 dp buttons
    expect(tester.getSize(find.byType(DriveActionBar)).height, 64);
    for (final key in ['speed', 'roadworks', 'closure', 'jam']) {
      final size = tester.getSize(find.byKey(ValueKey('action-$key')));
      expect(size.width, greaterThanOrEqualTo(76));
      expect(size.height, 64);
    }
  });

  testWidgets('the speed picker shows 10 to 130 in one flat grid and a lifting button', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.tap(find.byKey(const ValueKey('action-speed')));
    await tester.pumpAndSettle();
    for (final v in [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 0]) {
      expect(find.byKey(ValueKey('pick-sign-$v')), findsOneWidget, reason: '$v');
    }
    expect(find.text(Texts.speedGroupUrban), findsNothing);
    expect(_inPicker(Texts.pickerTitleLimit), findsOneWidget);
    expect(find.text(Texts.pickerSubtitle), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-cancel')), findsOneWidget);
    // the picker covers the whole screen
    expect(tester.getSize(find.byType(LimitPicker)), tester.getSize(find.byType(MaterialApp)));
  });

  testWidgets('picking a value sets the own limit and closes the picker', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.tap(find.byKey(const ValueKey('action-speed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-sign-50')));
    await tester.pumpAndSettle();
    expect(c.limits.own.sign, 50);
    expect(c.limits.shownLimit, 50);
    expect(find.byType(LimitPicker), findsNothing);
    expect(c.reports.all, isEmpty); // a plain limit puts no mark on the map
    expect(find.text('50'), findsOneWidget); // the badge on the button
  });

  testWidgets('the cross closes the picker without a change', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.tap(find.byKey(const ValueKey('action-speed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-close')));
    await tester.pumpAndSettle();
    expect(find.byType(LimitPicker), findsNothing);
    expect(c.limits.own.active, isFalse);
  });

  testWidgets('the picker closes by itself after 8 seconds', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.tap(find.byKey(const ValueKey('action-speed')));
    await tester.pumpAndSettle();
    await tester.pump(limitPickerTimeout + const Duration(seconds: 1));
    expect(limitPickerTimeout, const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.byType(LimitPicker), findsNothing);
  });

  testWidgets('roadworks: limit plus a mark; a second tap changes the limit, Ende ends them', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.tap(find.byKey(const ValueKey('action-roadworks')));
    await tester.pumpAndSettle();
    expect(_inPicker(Texts.pickerTitleRoadworks), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick-sign-60')));
    await tester.pumpAndSettle();
    expect(c.limits.shownLimit, 60);
    final mark = c.reports.ofKind(ReportKind.roadworks)!;
    expect(mark.kmh, 60);
    expect(mark.position, c.me);
    // a second tap opens the values again: a new limit, the mark stays
    await tester.tap(find.byKey(const ValueKey('action-roadworks')));
    await tester.pumpAndSettle();
    expect(_inPicker(Texts.pickerTitleRoadworks), findsOneWidget);
    expect(find.byKey(const ValueKey('roadworks-end')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick-sign-30')));
    await tester.pumpAndSettle();
    expect(c.limits.shownLimit, 30);
    expect(c.reports.openRoadworks!.kmh, 30);
    // the value in force tapped again stays
    await tester.tap(find.byKey(const ValueKey('action-roadworks')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-sign-30')));
    await tester.pumpAndSettle();
    expect(c.limits.shownLimit, 30);
    // Ende: the limit ends, the roadworks stay on the map with an end
    await tester.tap(find.byKey(const ValueKey('action-roadworks')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('roadworks-end')));
    await tester.pumpAndSettle();
    expect(c.limits.own.active, isFalse);
    expect(c.reports.openRoadworks, isNull);
    expect(c.reports.ofKind(ReportKind.roadworks)!.end, c.me);
  });

  testWidgets('roadworks with "ohne Tempolimit" keep the mark without a number', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.tap(find.byKey(const ValueKey('action-roadworks')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-sign-0')));
    await tester.pumpAndSettle();
    expect(c.limits.own.sign, liftSign);
    expect(c.reports.ofKind(ReportKind.roadworks)!.kmh, isNull);
  });

  testWidgets('a closure: tap sets the mark and says what came of the new route', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('action-closure')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(c.reports.has(ReportKind.closure), isTrue);
    // the test server knows only the straight way: honestly none
    expect(find.textContaining(Texts.detourNoneShort), findsOneWidget);
    expect(find.byKey(const ValueKey('detour-undo')), findsOneWidget);
    await tester.pump(detourNoticeTime + const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('detour-notice')), findsNothing);
  });

  testWidgets('"Rückgängig" in the strip lifts the report', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('action-jam')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('detour-undo')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(c.reports.all, isEmpty);
  });

  testWidgets('a closure that is on switches off with the second tap', (tester) async {
    await navigate(tester);
    await tester.pumpWidget(_app(c));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('action-closure')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('action-closure')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(c.reports.has(ReportKind.closure), isFalse);
  });

  testWidgets('every button has a label for TalkBack and VoiceOver', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(c));
    for (final label in [
      Texts.actionSpeedLimitSemantics,
      Texts.actionRoadworksSemantics,
      Texts.actionClosureSemantics,
      Texts.actionJamSemantics,
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    semantics.dispose();
  });

  testWidgets('in landscape the picker still fits on a 360 dp high screen', (tester) async {
    await navigate(tester);
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(c, landscape: true, size: const Size(800, 360)));
    await tester.tap(find.byKey(const ValueKey('action-speed')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('pick-sign-130')), findsOneWidget);
  });

  group('report on the map', () {
    final works = RoadReport(id: 'w', kind: ReportKind.roadworks, position: _start, madeAt: DateTime(2026), kmh: 60);

    testWidgets('roadworks show the limit and read it out', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ReportMarker(report: works, onTap: () {}),
          ),
        ),
      );
      expect(find.text('60'), findsOneWidget);
      expect(find.bySemanticsLabel(Texts.roadworksOnMapSemantics('60')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('closure and jam have their own label', (tester) async {
      final semantics = tester.ensureSemantics();
      for (final (kind, label) in [
        (ReportKind.closure, Texts.closureOnMapSemantics),
        (ReportKind.jam, Texts.jamOnMapSemantics),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: ReportMarker(
                report: RoadReport(id: 'x', kind: kind, position: _start, madeAt: DateTime(2026)),
                onTap: () {},
              ),
            ),
          ),
        );
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      semantics.dispose();
    });

    testWidgets('a tap asks, "Behalten" keeps it, "Aufheben" lifts mark and limit', (tester) async {
      await navigate(tester);
      c.limits.tapSign(60);
      c.reports.add(ReportKind.roadworks, _start, kmh: 60);
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox();
            },
          ),
        ),
      );
      final r = c.reports.all.single;
      askLiftReport(ctx, c, r);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Texts.roadworksLiftNo));
      await tester.pumpAndSettle();
      expect(c.reports.has(ReportKind.roadworks), isTrue);
      askLiftReport(ctx, c, r);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Texts.roadworksLiftYes));
      await tester.pumpAndSettle();
      expect(c.reports.has(ReportKind.roadworks), isFalse);
      expect(c.limits.own.active, isFalse);
    });
  });

  for (final scale in [1.0, 1.3]) {
    for (final size in [const Size(923, 411), const Size(411, 923)]) {
      testWidgets('the notice is read in full and "Rückgängig" sits below ($size, x$scale)', (tester) async {
        await navigate(tester);
        final wide = size.width > size.height;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: wide ? 297 : 390,
                    child: DetourNotice(controller: c),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() async {
          await c.reporter.reportBlock(ReportKind.closure);
        });
        await tester.pump();
        final text = find.byKey(const ValueKey('detour-text'));
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.widget<Text>(text).overflow, isNull);
        expect(tester.widget<Text>(text).maxLines, isNull);
        expect(box0(tester).height, lessThan(size.height));
        final undo = tester.getRect(find.byKey(const ValueKey('detour-undo')));
        final box = tester.getRect(find.byKey(const ValueKey('detour-notice')));
        expect(undo.top, greaterThanOrEqualTo(tester.getRect(text).bottom));
        expect(box.contains(undo.bottomRight), isTrue);
        expect(undo.height, greaterThanOrEqualTo(48));
        await tester.pump(detourNoticeTime + const Duration(seconds: 1));
      });
    }
  }
}
