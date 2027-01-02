import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/likely_way.dart';
import 'package:navi/logic/side_roads.dart';
import 'package:navi/logic/slip_signs.dart';
import 'package:navi/logic/way_ahead.dart';
import 'package:navi/logic/way_watch.dart';
import 'package:navi/services/offline/roads.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/speed_way.dart';
import 'package:navi/services/way_store.dart';

import 'support/fakes.dart';

const _m = 1 / 111195.0;
LatLng _p(double north, [double east = 0]) => LatLng(50.0005 + north * _m, 10.0005 + east * _m / 0.6428);

/// A motorway to the north and its exit: it leaves at 300 m, runs beside it 30 m to the
/// right and then turns away to the east.
const _motorway = [(0.0, 0.0), (300.0, 0.0), (3000.0, 0.0)];
const _exit = [(300.0, 0.0), (420.0, 30.0), (700.0, 32.0), (760.0, 90.0), (770.0, 400.0)];

List<LatLng> _line(List<(double, double)> pts) => [for (final (n, e) in pts) _p(n, e)];

RoadSet _roads() => RoadSet()
  ..addRaw([
    RawWay(1, _line(_motorway), const {'highway': 'motorway', 'ref': 'A 1', 'oneway': 'yes'}),
    RawWay(2, _line(_exit), const {'highway': 'motorway_link', 'oneway': 'yes'}),
  ], SideRoads.passable);

/// The bend sign of the exit, put in while driving along it.
final _bend = _p(690, 32);
const _bearing = 20.0;

class _Drive {
  final way = WayWatch(
    OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
    () {},
    run: (job) async => const [],
    files: () async => const [],
  );
  int looks = 0;

  _Drive() {
    WayWatch.testRoads = (me, heading) {
      looks++;
      return likelyWay(_roads(), me, heading);
    };
  }

  Future<void> fix(double north, double east, double heading) async {
    way.feedFree(_p(north, east), heading);
    for (var i = 0; i < 50 && way.busy; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }
}

void main() {
  tearDown(() => WayWatch.testRoads = null);

  group('free drive on the motorway beside an exit', () {
    late _Drive d;
    setUp(() async {
      d = _Drive();
      for (var n = 100.0; n <= 460; n += 30) {
        await d.fix(n, 2, 0);
      }
    });

    void onMotorway(String why) {
      expect(d.way.holds(_bend, _bearing), isFalse, reason: 'the exit: $why');
      expect(d.way.holds(_p(900), 0), isTrue, reason: 'the motorway: $why');
    }

    test('an arrow that points to the exit changes nothing', () async {
      onMotorway('before');
      for (final (n, heading) in [(490.0, 40.0), (520.0, 75.0), (550.0, 75.0), (580.0, 70.0), (610.0, 30.0)]) {
        await d.fix(n, 3, heading);
        onMotorway('at $n m');
      }
    });

    test('nor does a place beside the road for two fixes, with the arrow', () async {
      for (final (n, e, heading) in [(490.0, 20.0, 20.0), (520.0, 30.0, 30.0), (550.0, 3.0, 0.0)]) {
        await d.fix(n, e, heading);
        onMotorway('at $n m');
      }
    });

    test('nor does a fix far away', () async {
      await d.fix(490, 300, 90);
      onMotorway('jump');
      await d.fix(550, 2, 0);
      onMotorway('back');
    });

    test('a place some metres to the right does not bring the signs of the exit nearer', () async {
      for (var n = 490.0; n <= 670; n += 30) {
        await d.fix(n, 11, 10);
        onMotorway('at $n m');
      }
    });

    test('the road is looked for anew where the car is on it, not where the arrow points', () async {
      final d = _Drive();
      for (var n = 30.0; n <= 320; n += 29) {
        await d.fix(n, 2, 0);
      }
      expect(d.looks, 1);
      await d.fix(345, 11, 14); // on the exit, if that were true
      expect(d.looks, 2);
      await d.fix(370, 4, 0);
      expect(d.way.holds(_bend, _bearing), isFalse);
      expect(d.way.holds(_p(900), 0), isTrue);
    });

    test('beside the road for long it does not look at every fix', () async {
      final before = d.looks;
      for (var n = 490.0; n < 790; n += 10) {
        await d.fix(n, -14, 0);
      }
      expect(d.looks - before, lessThanOrEqualTo(8));
      onMotorway('on the hard shoulder');
    });
  });

  test('who takes the exit sees its signs in time, and those of the motorway no more', () async {
    final d = _Drive();
    for (var n = 100.0; n <= 300; n += 25) {
      await d.fix(n, 2, 0);
    }
    for (final (n, e) in [(325.0, 6.0), (350.0, 12.0), (375.0, 19.0), (400.0, 25.0), (420.0, 30.0), (440.0, 30.0)]) {
      await d.fix(n, e, 14);
    }
    expect(d.way.holds(_bend, _bearing), isTrue);
    expect(d.way.holds(_p(900), 0), isFalse);
    expect(d.way.ahead(_bend, _bearing), closeTo(250, 15));
  });

  group('signs of a slip road', () {
    final exit = SpeedWay.fromTags(2, _line(_exit), const {'highway': 'motorway_link'});
    final motorway = SpeedWay.fromTags(1, _line(_motorway), const {'highway': 'motorway'});
    final slips = SlipSigns()..take([exit, motorway]);
    final straight = WayAhead(_line(_motorway)), off = WayAhead(_line([_motorway.first, ..._exit]));
    // Put in with some inaccuracy: within reach of the motorway.
    final near = _p(600, 22);

    test('they are for those who drive there only', () {
      expect(straight.along(near, 0), isNotNull, reason: 'close enough to count without the map');
      expect(slips.elsewhere(near, 0, straight), isTrue);
      expect(slips.elsewhere(near, 0, off), isFalse);
    });

    test('a sign of the motorway stays, also at its edge and where the exit begins', () {
      expect(slips.elsewhere(_p(600, 6), 0, straight), isFalse);
      expect(slips.elsewhere(_p(340, 9), 0, straight), isFalse);
      expect(slips.elsewhere(_p(600, -20), 0, straight), isFalse, reason: 'no slip road there');
      expect(slips.elsewhere(near, 180, straight), isFalse, reason: 'nobody drives the exit that way');
    });

    test('the way ahead leaves them out', () async {
      WayWatch.testRoads = (_, _) => _line(_motorway);
      final d = WayWatch(
        OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        () {},
        files: () async => const [],
      )..feedFree(_p(400), 0);
      while (d.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      d.feedFree(_p(430), 0);
      expect(d.holds(near, 0), isTrue);
      d.slips.take([exit]);
      expect(d.holds(near, 0), isFalse);
      expect(d.holds(_p(600, 3), 0), isTrue);
    });
  });
}
