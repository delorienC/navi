import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/day_night.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/screens/map_screen.dart';
import 'package:navi/services/accident_spots.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/texts_caution.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/osm_attribution.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/strip_capsule.dart';
import 'package:navi/widgets/warning_strip.dart';

import 'support/accident_file.dart';
import 'support/flutter_fonts.dart';
import 'support/harness.dart';
import 'support/known_roads.dart';

final _shots = Platform.environment['NAVI_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(
      Offset.zero & tester.view.physicalSize,
    );
    final b = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

const _metre = 1 / 111195.0;

/// Northwards from 50 N, [m] metres away.
Position _north(double m, double speed) => Position(
  latitude: 50 + m * _metre,
  longitude: 10,
  timestamp: DateTime(2026, 12, 29, 12).add(Duration(milliseconds: (m / speed * 1000).round())),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: 0,
);

Map<String, Object> _way(int id, double from, double to, String limit) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': 'primary', 'maxspeed': limit},
  'geometry': [
    for (var i = 0; i <= 10; i++) {'lat': 50 + (from + (to - from) * i / 10) * _metre, 'lon': 10.0},
  ],
};

/// A country road where 100 falls to 60 after 600 metres.
FakeServers _falling() => FakeServers()
  ..routeRef = 'L 3001'
  ..overpassWays = [_way(1, 0, 600, '100'), _way(2, 600, 1200, '60')];

/// A jam from 800 to 1000 metres.
Map<String, Object> _jam() => {
  'warning': [
    {
      'identifier': 'TEST_JAM_1',
      'isBlocked': 'false',
      'future': false,
      'title': 'A8 | Teststrecke',
      'subtitle': ' Süd -> Nord',
      'abnormalTrafficType': 'QUEUING_TRAFFIC',
      'coordinate': {'lat': 50 + 800 * _metre, 'long': 10.0},
      'description': ['Ereignismeldung:', '- Im Stillstand'],
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          for (final m in [800, 900, 1000]) [10.0, 50 + m * _metre],
        ],
      },
    },
  ],
};

/// The screen of the app with roads that are kept in memory only.
class NaviMemoryApp extends StatefulWidget {
  final bool dark;
  const NaviMemoryApp({super.key, required this.dark});

  @override
  State<NaviMemoryApp> createState() => _NaviMemoryAppState();
}

class _NaviMemoryAppState extends State<NaviMemoryApp> {
  final _controller = NaviController(overpass: OverpassService());
  final _night = DayNight();

  @override
  void dispose() {
    _controller.dispose();
    _night.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: widget.dark ? darkTheme() : lightTheme(),
    home: MapScreen(controller: _controller, night: _night..choice = widget.dark ? NightMap.always : NightMap.never),
  );
}

/// The hints to be careful on the whole screen of the app.
void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  setUp(() {
    const base = 'dev.fluttercommunity.plus/sensors/';
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['method', 'accelerometer', 'user_accel', 'gyroscope', 'magnetometer', 'barometer']) {
      messenger.setMockMethodCallHandler(MethodChannel('$base$name'), (_) async => null);
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });
  tearDown(() => AccidentSpots.instance = AccidentSpots());
  setUpAll(() async {
    for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
      await (FontLoader(f)..addFont(File('$flutterFonts/$n').readAsBytes().then(ByteData.sublistView))).load();
    }
  });

  /// Drives up to [to] metres at [speed] m/s, with a goal or [free].
  Future<void> run(
    WidgetTester tester,
    Size size, {
    required FakeServers servers,
    required double to,
    required double speed,
    required Future<void> Function() then,
    double scale = 1,
    bool dark = false,
    bool free = false,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final view = MapViewSettings(
      appearance: dark ? Appearance.dark : Appearance.light,
      night: dark ? NightMap.always : NightMap.never,
    );
    await runNavi(
      tester,
      size,
      servers,
      // Roads kept in memory: those on the disk would need real time.
      app: () => NaviMemoryApp(dark: dark),
      prefs: {'note_settings': '{"ask":false,"send":false}', 'map_view': view.encode()},
      (gps, settle) async {
        gps.positions.add(_north(0, speed));
        await settle();
        if (!free) {
          tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
            const TapPosition(Offset.zero, Offset.zero),
            const LatLng(50.01, 10),
          );
          await settle();
          await tester.ensureVisible(find.text('Starten'));
          await tester.tap(find.text('Starten').hitTestable());
          await settle();
        }
        for (var m = speed; m <= to; m += speed) {
          gps.positions.add(_north(m, speed));
          await settle();
        }
        await then();
      },
    );
  }

  const portrait = Size(412, 915), landscape = Size(915, 412), iPhone = Size(390, 844);
  Finder hint(Size size, String title, String capsule) =>
      size.width > size.height ? find.widgetWithText(StripCapsule, capsule) : find.widgetWithText(WarningStrip, title);
  Color fill(WidgetTester tester, Finder f) => switch (tester.widget(f)) {
    final WarningStrip s => s.fill,
    final StripCapsule s => s.fill,
    _ => Colors.transparent,
  };

  for (final (size, scale, dark, free) in [
    (portrait, 1.0, false, false),
    (portrait, 1.0, true, false),
    (landscape, 1.0, false, false),
    (landscape, 1.0, true, false),
    (portrait, 1.0, false, true),
    (landscape, 1.0, true, true),
    (portrait, 2.0, false, false),
    (landscape, 2.0, false, false),
    (iPhone, 1.0, false, false),
  ]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}_${scale}_${dark ? 'dunkel' : 'hell'}';
    testWidgets('accidents ahead: $name free $free', (tester) async {
      AccidentSpots.instance = accidentSpots(const [LatLng(50.0060, 10)]);
      await run(
        tester,
        size,
        servers: FakeServers(),
        to: 540,
        speed: 20,
        scale: scale,
        dark: dark,
        free: free,
        then: () async {
          await _shot(tester, 'unfall_${name}_${free ? 'frei' : 'ziel'}');
          final f = hint(size, CautionTexts.title, CautionTexts.capsule(130));
          expect(f, findsOneWidget);
          expect(fill(tester, f), warnAmber);
          if (size.height > size.width) expect(find.text(CautionTexts.detail(130)), findsOneWidget);
        },
      );
    });

    if (free) continue; // the limits of the map are only known ahead on a route
    testWidgets('strong drop: $name', (tester) async {
      await run(
        tester,
        size,
        servers: _falling(),
        to: 476,
        speed: 28,
        scale: scale,
        dark: dark,
        then: () async {
          await _shot(tester, 'limit_$name');
          final f = size.width > size.height ? find.byType(StripCapsule) : find.byType(WarningStrip);
          expect(f, findsOneWidget);
          expect(fill(tester, f), warnAmber);
          if (size.height > size.width) expect(find.text('Vorsicht: höchstens 60'), findsOneWidget);
        },
      );
    });
  }

  testWidgets('both at once stand below each other, the limit first', (tester) async {
    AccidentSpots.instance = accidentSpots(const [LatLng(50.0060, 10)]);
    await run(
      tester,
      portrait,
      servers: _falling(),
      to: 476,
      speed: 28,
      then: () async {
        await _shot(tester, 'beide');
        final strips = tester.widgetList<WarningStrip>(find.byType(WarningStrip)).toList();
        expect(strips.map((s) => s.text), [contains('60'), CautionTexts.title]);
      },
    );
  });

  for (final (size, seen) in [(portrait, 2), (landscape, 1)]) {
    testWidgets('a jam stands before the accidents, the limit first: ${size.width.toInt()}', (tester) async {
      AccidentSpots.instance = accidentSpots(const [LatLng(50.0060, 10)]);
      await run(
        tester,
        size,
        servers: _falling()
          ..routeRef = 'A 8'
          ..autobahn['A8/warning'] = _jam(),
        to: 476,
        speed: 28,
        then: () async {
          await _shot(tester, 'stau_${size.width.toInt()}');
          final strips = size == portrait
              ? [for (final s in tester.widgetList<WarningStrip>(find.byType(WarningStrip))) s.text]
              : [for (final s in tester.widgetList<StripCapsule>(find.byType(StripCapsule))) s.text];
          expect(strips, hasLength(seen));
          expect(strips.first, contains('60'));
          if (seen == 2) expect(strips.last, contains('Stau'));
          expect(find.text(CautionTexts.title), findsNothing);
        },
      );
    });
  }

  for (final (dark, on) in [(false, true), (true, false)]) {
    testWidgets('the switch in the map sheet, dark $dark', (tester) async {
      tester.view.physicalSize = portrait;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      MapViewSettings? got;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Roboto', brightness: dark ? Brightness.dark : Brightness.light),
          home: Scaffold(
            body: MapViewPanel(
              settings: MapViewSettings(caution: on),
              onChanged: (s) => got = s,
            ),
          ),
        ),
      );
      await tester.scrollUntilVisible(find.text(CautionTexts.switchNote), 200, scrollable: find.byType(Scrollable));
      await tester.pumpAndSettle();
      await _shot(tester, 'schalter_${on ? 'an' : 'aus'}');
      await tester.tap(find.text(CautionTexts.switchTitle));
      expect(got?.caution, !on);
    });
  }

  testWidgets('the switch reaches the drive', (tester) async {
    AccidentSpots.instance = accidentSpots(const [LatLng(50.0060, 10)]);
    await runNavi(
      tester,
      portrait,
      FakeServers(),
      prefs: {'map_view': const MapViewSettings(caution: false).encode()},
      (gps, settle) async {
        for (var m = 0.0; m <= 540; m += 20) {
          gps.positions.add(_north(m, 20));
          await settle();
        }
        expect(find.text(CautionTexts.title), findsNothing);
      },
    );
  });

  testWidgets('the sources name the Unfallatlas and its licence', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: OsmAttribution())));
    await tester.tap(find.byType(OsmAttribution));
    await tester.pumpAndSettle();
    expect(find.textContaining('www.govdata.de/dl-de/by-2-0'), findsOneWidget);
  });
}
