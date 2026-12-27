import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/road_data.dart';
import 'package:navi/services/road_data/phone_network.dart';
import 'package:navi/services/road_data/state_info.dart';
import 'package:navi/texts_road_data.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/road_data_page.dart';
import 'package:navi/widgets/road_data_status.dart';

import 'support/harness.dart';

class _Mobile extends PhoneNetwork {
  @override
  Future<bool> unmetered() async => false;
}

/// Loads nothing; records what the screen asks of it.
class _Data extends RoadData {
  _Data() : super(base: 'http://example.invalid', list: () async => '', network: _Mobile());
  final answers = <bool>[];
  final wanted = <String>[];
  int stopped = 0;

  @override
  Future<void> init() async {
    states = [StateInfo('bayern', 'Bayern', 200000000, const []), StateInfo('hessen', 'Hessen', 10000000, const [])];
    present['hessen'] = (date: '2026-12-23', size: 10000000, land: false);
  }

  @override
  Future<void> route(List<LatLng> line) async {
    await init();
    if (consent == null && question.isEmpty) {
      question = ['bayern'];
      notifyListeners();
    }
  }

  @override
  Future<void> answer(bool yes) async {
    answers.add(yes);
    consent = yes;
    question = [];
    notifyListeners();
  }

  @override
  Future<void> want(Iterable<String> ids, {bool first = false, bool update = false}) async => wanted.addAll(ids);

  int deleted = 0;
  @override
  Future<void> deleteAll() async => deleted++;

  @override
  Future<void> cancel() async {
    stopped++;
    loading = null;
    notifyListeners();
  }

  void load(String id) {
    loading = id;
    progress = 0.4;
    notifyListeners();
  }
}

void main() {
  late _Data data;
  late RoadData before;
  setUp(() {
    before = RoadData.instance;
    RoadData.instance = data = _Data();
  });
  tearDown(() => RoadData.instance = before);

  Position at(double lat, double speed, int second) {
    final p = fix(lat, 10, speed: speed);
    return Position.fromMap({...p.toJson(), 'timestamp': p.timestamp.millisecondsSinceEpoch + second * 1000});
  }

  testWidgets('asks before the first load only while the car stands', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      gps.positions.add(at(50, 0, 0));
      await settle();
      await settle();
      expect(find.text('Offline-Karten laden?'), findsOneWidget);
      expect(find.textContaining('Bayern · 200 MB'), findsOneWidget);
      // driving off takes the question away
      gps.positions.add(at(50.0002, 14, 1));
      await settle();
      await settle();
      expect(find.text('Offline-Karten laden?'), findsNothing);
      gps.positions.add(at(50.0004, 0, 2));
      await settle();
      await settle();
      await tester.tap(find.text('Zustimmen'));
      await settle();
      expect(data.answers, [true]);
    });
  });

  testWidgets('the page lists the states; loading asks first', (tester) async {
    await data.init();
    await tester.pumpWidget(const MaterialApp(home: RoadDataPage()));
    expect(find.text('geladen, Stand 12.2026, 10 MB'), findsOneWidget);
    expect(find.text('nicht geladen, 200 MB'), findsOneWidget);
    expect(tester.getSize(find.byType(OutlinedButton).first).height, 56);
    expect(find.text('Belegt: 10 MB'), findsOneWidget);
    expect(find.text('Löschen'), findsOneWidget, reason: 'every state can go');
    await tester.tap(find.text('Laden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zustimmen'));
    await tester.pumpAndSettle();
    expect(data.answers, [true]);
  });

  testWidgets('the whole country: asks without Wi-Fi, shows how far it is, stops, deletes; always as high', (
    tester,
  ) async {
    await data.init();
    data.consent = true;
    await tester.pumpWidget(const MaterialApp(home: RoadDataPage()));
    double below() => tester.getTopLeft(find.text(RoadDataTexts.allHint)).dy;
    final high = below();
    expect(find.bySemanticsLabel('Die fehlenden Daten laden, noch 200 MB.'), findsOneWidget);
    await tester.tap(find.text('Ganz Deutschland laden, noch 200 MB'));
    await tester.pumpAndSettle();
    expect(find.text('Ohne WLAN laden?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(data.wanted, isEmpty);
    await tester.tap(find.text('Ganz Deutschland laden, noch 200 MB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trotzdem laden'));
    await tester.pumpAndSettle();
    expect(data.wanted, ['bayern']);
    data.queue.add('bayern');
    data.load('bayern');
    await tester.pump();
    expect(find.text('Bayern: 40 Prozent · 1 von 16 fertig'), findsOneWidget);
    expect(below(), high);
    expect(find.byTooltip('Laden abbrechen'), findsOneWidget, reason: 'one place to stop everything');
    await tester.tap(find.byTooltip('Laden abbrechen'));
    expect(data.stopped, 1);
    data.queue.clear();
    data.present['bayern'] = (date: '2026-12-23', size: 200000000, land: false);
    data.load('');
    data.loading = null;
    await tester.pump();
    expect(find.text('Ganz Deutschland ist geladen'), findsOneWidget);
    expect(below(), high);
    await tester.tap(find.text('Alle löschen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('210 MB werden vom Handy gelöscht'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Alle löschen'));
    await tester.pumpAndSettle();
    expect(data.deleted, 1);
  });

  testWidgets('a state that waits for another one says so', (tester) async {
    data.consent = true;
    await data.init();
    data.states.add(StateInfo('sachsen', 'Sachsen', 9000000, const []));
    data.queue.addAll(['bayern']);
    await tester.pumpWidget(const MaterialApp(home: RoadDataPage()));
    expect(find.text('wartet, 200 MB'), findsOneWidget);
    expect(find.text('nicht geladen, 9 MB'), findsOneWidget);
  });

  testWidgets('a state without its map says so and can load the rest', (tester) async {
    data.consent = true;
    data.states = [StateInfo('hessen', 'Hessen', 10000000, const [], land: 7000000)];
    data.present['hessen'] = (date: '2026-12-23', size: 10000000, land: false);
    await tester.pumpWidget(const MaterialApp(home: RoadDataPage()));
    expect(find.text('Karte fehlt noch, 7 MB'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Laden'));
    expect(data.wanted, ['hessen']);
    data.present['hessen'] = (date: '2026-12-23', size: 17000000, land: true);
    data.load('');
    data.loading = null;
    await tester.pump();
    expect(find.textContaining('geladen, Stand'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Löschen'), findsOneWidget);
  });

  testWidgets('when the state of the destination has arrived the routes are looked for again', (tester) async {
    final servers = FakeServers();
    await runNavi(tester, const Size(412, 915), servers, (gps, settle) async {
      data.consent = true;
      gps.positions.add(at(50, 0, 0));
      await settle();
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
        const TapPosition(Offset.zero, Offset.zero),
        const LatLng(50.01, 10),
      );
      await settle();
      await settle();
      final before = servers.routeRequests;
      data.present['bayern'] = (date: '2026-12-23', size: 200000000, land: false);
      data.load('');
      await settle();
      await settle();
      expect(servers.routeRequests, before + 1);
    });
  });

  for (final (size, scale, dark) in const [
    (Size(360, 640), 1.0, false),
    (Size(360, 640), 2.0, false),
    (Size(412, 915), 1.0, true),
  ]) {
    testWidgets('page $size x$scale dark $dark fits in all states', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await data.init();
      data.states = StateInfo.parse(File('assets/roads/states.json').readAsStringSync());
      if (Platform.environment['NAVI_SHOTS'] != null) {
        await tester.runAsync(() async {
          final dir = '${Platform.environment['HOME']}/.local/share/flutter/bin/cache/artifacts/material_fonts';
          for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
            await (FontLoader(f)..addFont(File('$dir/$n').readAsBytes().then(ByteData.sublistView))).load();
          }
        });
      }
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: dark ? darkTheme() : lightTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const RoadDataPage(),
          ),
        ),
      );
      Future<void> shot(String name) async {
        expect(tester.takeException(), isNull, reason: name);
        final folder = Platform.environment['NAVI_SHOTS'];
        if (folder == null) return;
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$folder/daten-${size.width.toInt()}-$scale-$dark-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      expect(tester.getRect(find.byType(FilledButton)).bottom, lessThan(size.height), reason: 'seen without scrolling');
      await shot('knopf');
      data.queue.addAll(data.missing);
      data.load('bayern');
      await tester.pump();
      await shot('laedt');
      data.queue.clear();
      for (final s in data.states) {
        data.present[s.id] = (date: '2026-12-22', size: s.size, land: false);
      }
      data.load('');
      data.loading = null;
      await tester.pump();
      await shot('da');
    });
  }

  testWidgets('the line while loading, with a button to stop', (tester) async {
    await data.init();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: RoadDataLine())));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    data.load('bayern');
    await tester.pump();
    expect(find.text('Bayern wird geladen'), findsOneWidget);
    await tester.tap(find.byTooltip('Laden abbrechen'));
    await tester.pump();
    expect((data.stopped, find.byType(LinearProgressIndicator).evaluate().length), (1, 0));
  });
}
