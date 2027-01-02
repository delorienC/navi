import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/own_marks.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_own_marks.dart';
import 'package:navi/widgets/map_signs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres) => LatLng(50 + metres * _m, 10);

OwnTrail _trail(LatLng? from, {int kmh = 50}) => OwnTrail(
  sign: kmh,
  kmh: kmh,
  roadClass: RoadClass.urban,
  from: from,
  to: _at(2000),
  startedAt: DateTime(2026, 12, 20),
  endedAt: DateTime(2026, 12, 20),
);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  group('ownMarks', () {
    test('every saved stretch with a start gets a mark, newest first', () {
      final marks = ownMarks([_trail(_at(100), kmh: 30), _trail(null), _trail(_at(900), kmh: 70)]);
      expect(marks.map((m) => m.kmh), [70, 30]);
    });

    test('a lifted limit is a mark too', () {
      expect(ownMarks([_trail(_at(100), kmh: -1)]).single.kmh, -1);
    });

    test('the same limit at the same place shows once, the one in force wins', () {
      final marks = ownMarks([_trail(_at(100)), _trail(_at(110))], currentFrom: _at(105), currentKmh: 50);
      expect(marks, hasLength(1));
      expect(marks.single.current, isTrue);
    });

    test('a short stretch has its direction, too', () {
      final short = _trail(_at(100)).copyWith(to: _at(108));
      expect(ownMarks([short]).single.bearing, closeTo(0, 1));
    });

    test('another limit at the same place stays', () {
      expect(ownMarks([_trail(_at(100)), _trail(_at(105), kmh: 30)]), hasLength(2));
    });
  });

  group('SpeedWatch marks', () {
    final route = RoutingService.parseOsrm(osrmNorth(ref: 'A 8'), TravelMode.car).first;
    late StorageService storage;
    late int changes;
    late SpeedWatch watch;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storage = StorageService();
      changes = 0;
      watch = SpeedWatch(OverpassService(), storage: storage, onChange: () => changes++);
    });

    test('saved stretches are shown without a navigation', () async {
      await storage.addOwnTrail(_trail(_at(100), kmh: 30));
      expect(watch.marks, isEmpty);
      await watch.loadMarks();
      expect(watch.marks.single.kmh, 30);
    });

    test('a limit set now shows at once, and after it ends it stays once', () async {
      watch.start(route);
      await _settle();
      watch.update(_at(300), 0, 14, along: 300);
      watch.tapSign(30);
      expect(watch.marks.single.current, isTrue);
      watch.update(_at(800), 0, 14, along: 800);
      watch.tapSign(30); // off
      expect(watch.marks.single.current, isFalse);
      await _settle();
      expect(watch.marks, hasLength(1));
      expect(changes, greaterThan(0));
    });

    test('switching a remembered limit off takes its mark away', () async {
      await storage.addOwnTrail(_trail(_at(300), kmh: 30));
      await watch.loadMarks();
      watch.start(route);
      await _settle();
      watch.update(_at(400), 0, 14, along: 400);
      expect(watch.marks, hasLength(1));
      watch.tapSign(30);
      await _settle();
      expect(watch.marks, isEmpty);
    });
  });

  test('on the map a limit and a lifted one are named', () {
    expect(limitSign(OwnMark(_at(100), 50)).label, OwnMarkTexts.semantics(50));
    expect(limitSign(OwnMark(_at(100), -1)).label, OwnMarkTexts.liftedSemantics);
  });
}
