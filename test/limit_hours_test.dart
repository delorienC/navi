import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/note_text.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/own_marks.dart';
import 'package:navi/logic/remembered_limits.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/widgets/own_mark.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/time_board.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _south = LatLng(50.004, 10.0);
const _day = TimeWindow(6 * 60, 22 * 60); // 6 to 22
const _night = TimeWindow(22 * 60, 6 * 60); // 22 to 6, over midnight

OverpassService _overpass() => OverpassService(
  client: MockClient(
    (_) async => jsonResponse({
      'elements': [
        {
          'type': 'way',
          'id': 1,
          'tags': {'highway': 'primary', 'maxspeed': '100'},
          'geometry': [
            for (var i = 0; i <= 10; i++) {'lat': 50.0 + 0.0018 * i, 'lon': 10.0},
          ],
        },
      ],
    }),
  ),
  wait: (_) async {},
);

void main() {
  group('TimeWindow', () {
    test('a window inside one day holds from its start to just before its end', () {
      expect(_day.contains(DateTime(2026, 1, 1, 6)), isTrue);
      expect(_day.contains(DateTime(2026, 1, 1, 21, 59)), isTrue);
      expect(_day.contains(DateTime(2026, 1, 1, 22)), isFalse);
      expect(_day.contains(DateTime(2026, 1, 1, 5, 59)), isFalse);
    });

    test('22 to 6 holds over midnight', () {
      expect(_night.contains(DateTime(2026, 1, 1, 23)), isTrue);
      expect(_night.contains(DateTime(2026, 1, 1, 0, 30)), isTrue);
      expect(_night.contains(DateTime(2026, 1, 1, 12)), isFalse);
      expect(_night.contains(DateTime(2026, 1, 1, 6)), isFalse);
    });

    test('half hours stay short, equal times are no window', () {
      expect(const TimeWindow(390, 1320).label, '6:30–22');
      expect(TimeWindow.valid(360, 360), isFalse);
      expect(TimeWindow.valid(0, 1440), isFalse);
      expect(_day.nextSwitch(DateTime(2026, 1, 1, 10)), 22 * 60);
      expect(_day.nextSwitch(DateTime(2026, 1, 1, 23)), 6 * 60);
    });

    test('a saved stretch keeps its hours; an old one without hours still reads', () {
      final t = OwnTrail(
        sign: 80,
        kmh: 80,
        roadClass: RoadClass.rural,
        from: _south,
        to: _south,
        startedAt: DateTime(2026),
        endedAt: DateTime(2026),
        window: _day,
      );
      expect(OwnTrail.decode(t.encode())!.window, _day);
      final old = t.encode().replaceAll(RegExp(r',"win":\[\d+,\d+\]'), '');
      expect(old.contains('win'), isFalse);
      expect(OwnTrail.decode(old)!.window, isNull);
      expect(OwnTrail.decode(old)!.kmh, 80);
    });
  });

  group('OwnLimit with hours', () {
    test('outside its hours the limit is set but holds nothing; the clock decides', () {
      var now = DateTime(2026, 1, 1, 12);
      final own = OwnLimit(() => now);
      own.tap(80, SpeedLimit.unknown, window: _night);
      expect(own.active, isTrue);
      expect(own.limit, isNull);
      expect(own.setLimit, const SpeedLimit.kmh(80));
      now = DateTime(2026, 1, 1, 23);
      expect(own.limit, const SpeedLimit.kmh(80));
    });

    test('what held before goes on outside the hours', () {
      final now = DateTime(2026, 1, 1, 12);
      final own = OwnLimit(() => now);
      own.tap(60, SpeedLimit.unknown);
      own.tap(80, SpeedLimit.unknown, window: _night);
      expect(own.limit, const SpeedLimit.kmh(60));
    });

    test('the same sign with other hours replaces it, with the same hours it switches off', () {
      final own = OwnLimit(() => DateTime(2026, 1, 1, 12));
      own.tap(80, SpeedLimit.unknown);
      own.tap(80, SpeedLimit.unknown, window: _day);
      expect(own.window, _day);
      own.tap(80, SpeedLimit.unknown, window: _day);
      expect(own.active, isFalse);
    });
  });

  group('SpeedWatch with hours', () {
    var now = DateTime(2026, 12, 21, 12);
    late StorageService storage;
    late int changes;
    late SpeedWatch watch;
    final route = RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first;

    Future<void> drive({double speed = 20}) async {
      watch.update(_south, 0, speed);
      watch.update(_south, 0, speed);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 21, 12);
      storage = StorageService();
      changes = 0;
      watch = SpeedWatch(_overpass(), storage: storage, now: () => now, onChange: () => changes++);
      watch.start(route);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await drive();
    });

    tearDown(() => watch.dispose());

    test('a limit outside its hours is kept but neither shown nor warned about', () async {
      watch.tapSign(80, window: _night);
      expect(watch.own.active, isTrue);
      expect(watch.shownLimit, 100, reason: 'what held before: the map');
      watch.update(_south, 0, 25); // 90 km/h: over 80, not over 100
      expect(watch.over, isFalse);
      expect(watch.shownWindow, isNull);
      expect(watch.marks.single.window, _night);
    });

    test('inside its hours it holds and shows its board', () async {
      watch.tapSign(80, window: _day);
      expect(watch.shownLimit, 80);
      expect(watch.shownWindow, _day);
      watch.update(_south, 0, 25);
      expect(watch.over, isTrue);
    });

    test('the limit switches by itself when the clock reaches the border', () async {
      watch.tapSign(80, window: _day);
      expect(watch.shownLimit, 80);
      await drive();
      now = DateTime(2026, 12, 21, 22, 1);
      final before = changes;
      await drive();
      expect(watch.shownLimit, 100);
      expect(changes, greaterThan(before), reason: 'the screen is told');
      now = DateTime(2026, 12, 22, 6, 1);
      await drive();
      expect(watch.shownLimit, 80);
    });

    test('the stretch is saved with its hours and sets the limit again on the next pass', () async {
      watch.tapSign(80, window: _day);
      watch.release();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final saved = await storage.ownTrails();
      expect(saved.single.window, _day);
      expect(saved.single.kmh, 80);
    });

    Future<SpeedWatch> nextPass(TimeWindow? window) async {
      await storage.addOwnTrail(
        OwnTrail(
          sign: 80,
          kmh: 80,
          roadClass: RoadClass.rural,
          from: const LatLng(50.004, 10.0),
          to: const LatLng(50.012, 10.0),
          startedAt: DateTime(2026),
          endedAt: DateTime(2026),
          window: window,
        ),
      );
      final w = SpeedWatch(_overpass(), storage: storage, now: () => now);
      addTearDown(w.dispose);
      w.start(route);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      w.update(const LatLng(50.0, 10.0), 0, 20, along: 0);
      w.update(const LatLng(50.0042, 10.0), 0, 20, along: 465);
      return w;
    }

    test('on the next pass a stretch with hours holds only in them, one without hours always', () async {
      final night = await nextPass(_night);
      expect(night.own.window, _night);
      expect(night.shownLimit, 100, reason: 'noon: the saved 80 is not due');
      now = DateTime(2026, 12, 21, 23);
      night.update(const LatLng(50.0043, 10.0), 0, 20, along: 480);
      expect(night.shownLimit, 80);
      SharedPreferences.setMockInitialValues({});
      storage = StorageService();
      now = DateTime(2026, 12, 21, 12);
      final plain = await nextPass(null); // saved before there were hours
      expect(plain.shownLimit, 80);
    });

    test('a saved limit with hours comes back after a restart', () async {
      await storage.setOwnLimit(80, 80, now, window: _day);
      final again = SpeedWatch(_overpass(), storage: storage, now: () => now);
      addTearDown(again.dispose);
      again.start(route);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(again.own.window, _day);
    });

    test('a stretch outside its hours gives no hint and holds no stretch', () {
      final t = OwnTrail(
        sign: 80,
        kmh: 80,
        roadClass: RoadClass.rural,
        from: _south,
        to: _south,
        startedAt: DateTime(2026),
        endedAt: DateTime(2026),
        window: _night,
      );
      final s = RememberedStretch(0, 100, t);
      expect(s.holdsAt(DateTime(2026, 1, 1, 12)), isFalse);
      expect(s.holdsAt(DateTime(2026, 1, 1, 23)), isTrue);
    });
  });

  test('the note for OpenStreetMap names the hours', () {
    final n = DriveNote(
      id: 's1',
      kind: NoteKind.speed,
      position: _south,
      time: DateTime(2026, 12, 21, 14, 5),
      ownKmh: 80,
      mapKmh: 100,
      window: _day,
    );
    expect(noteBody(n), contains('von 6 bis 22 Uhr'));
    expect(noteBody(n), contains('from 6 to 22 h'));
  });

  group('signs', () {
    Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );

    testWidgets('the big sign carries a board with the hours', (t) async {
      await t.pumpWidget(host(const MapLimitSign(limit: 80, own: true, window: _day)));
      await t.pumpAndSettle();
      expect(find.byType(TimeBoard), findsOneWidget);
      expect(find.text('6–22 Uhr'), findsOneWidget);
      expect(t.getSize(find.byType(TimeBoard)), const Size(72, 24));
      expect(find.bySemanticsLabel(RegExp('Limit 80, gilt von 6 bis 22 Uhr')), findsOneWidget);
    });

    testWidgets('without hours there is no board', (t) async {
      await t.pumpWidget(host(const MapLimitSign(limit: 80, own: true)));
      await t.pumpAndSettle();
      expect(find.byType(TimeBoard), findsNothing);
    });

    testWidgets('on the map the board is small and says only the hours', (t) async {
      await t.pumpWidget(
        host(
          SizedBox(
            width: 40,
            height: 76,
            child: OwnMarkSign(mark: OwnMark(_south, 80, window: _day)),
          ),
        ),
      );
      expect(find.text('6–22'), findsOneWidget);
      expect(t.getSize(find.byType(TimeBoard)), const Size(40, 16));
    });
  });
}
