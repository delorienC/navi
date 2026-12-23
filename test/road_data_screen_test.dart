import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/road_data.dart';
import 'package:navi/services/road_data/state_info.dart';
import 'package:navi/widgets/road_data_page.dart';
import 'package:navi/widgets/road_data_status.dart';

import 'support/harness.dart';

/// Loads nothing; records what the screen asks of it.
class _Data extends RoadData {
  _Data() : super(base: 'http://example.invalid', list: () async => '');
  final answers = <bool>[];
  final wanted = <String>[];
  int stopped = 0;

  @override
  Future<void> init() async {
    states = [StateInfo('bayern', 'Bayern', 200000000, const []), StateInfo('hessen', 'Hessen', 10000000, const [])];
    present['hessen'] = (date: '2026-12-23', size: 10000000, shipped: true);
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
      expect(find.text('Straßendaten laden?'), findsOneWidget);
      expect(find.textContaining('Bayern · 200 MB'), findsOneWidget);
      // driving off takes the question away
      gps.positions.add(at(50.0002, 14, 1));
      await settle();
      await settle();
      expect(find.text('Straßendaten laden?'), findsNothing);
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
    expect(find.text('in der App enthalten'), findsOneWidget);
    expect(find.text('nicht geladen, 200 MB'), findsOneWidget);
    expect(tester.getSize(find.byType(OutlinedButton)), const Size(96, 56));
    expect(find.text('Belegt: 10 MB'), findsOneWidget);
    expect(find.text('Löschen'), findsNothing, reason: 'the shipped state stays');
    await tester.tap(find.text('Laden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zustimmen'));
    await tester.pumpAndSettle();
    expect(data.answers, [true]);
  });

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
