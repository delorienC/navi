import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/testing.dart';
import 'package:navi/logic/likely_way.dart';
import 'package:navi/logic/side_roads.dart';
import 'package:navi/logic/way_ahead.dart';
import 'package:navi/logic/way_watch.dart';
import 'package:navi/services/offline/roads.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/way_store.dart';

import 'support/fakes.dart';

const _m = 1 / 111195.0;
LatLng _p(double north, [double east = 0]) => LatLng(50.0005 + north * _m, 10.0005 + east * _m / 0.6428);

int _id = 0;
RawWay _way(List<(double, double)> pts, [Map<String, String> tags = const {}]) =>
    RawWay(++_id, [for (final (n, e) in pts) _p(n, e)], {'highway': 'residential', ...tags});
RoadSet _set(List<RawWay> ways) => RoadSet()..addRaw(ways, SideRoads.passable);

/// North for 500 m, then a bend to the east.
const _bend = [(0.0, 0.0), (300.0, 0.0), (500.0, 0.0), (550.0, 50.0), (560.0, 100.0), (560.0, 900.0)];

void main() {
  group('WayAhead', () {
    final way = WayAhead([for (final (n, e) in _bend) _p(n, e)]);

    test('a sign on the way in the direction of travel counts, with its metres', () {
      expect(way.along(_p(200, 5), 0), closeTo(200, 3));
      expect(way.along(_p(560, 400), 90), isNotNull, reason: 'also after the bend');
      expect(way.along(_p(200), null), isNotNull, reason: 'direction unknown');
    });

    test('beside it, across it and the other way it does not', () {
      expect(way.along(_p(200, 60), 0), isNull);
      expect(way.along(_p(200, 0), 90), isNull, reason: 'on a crossing road');
      expect(way.along(_p(200, -12), 180), isNull, reason: 'the other side of the road');
      expect(way.along(_p(900, 0), 0), isNull, reason: 'straight on, where the way bends');
    });
  });

  group('likelyWay', () {
    double north(LatLng p) => (p.latitude - 50.0005) / _m;

    test('it follows the bend of the road', () {
      final line = likelyWay(_set([_way(_bend)]), _p(100), 0);
      expect(WayAhead(line).along(_p(560, 600), 90), isNotNull);
    });

    test('it goes straight on over a junction, not into the side road', () {
      final line = likelyWay(
        _set([
          _way([(0, 0), (300, 0), (900, 0)]),
          _way([(300, -400), (300, 0), (300, 400)]),
        ]),
        _p(100),
        0,
      );
      expect(north(line.last), closeTo(900, 3));
    });

    test('where the road meets another one nobody knows: it ends', () {
      final line = likelyWay(
        _set([
          _way([(0, 0), (300, 0)]),
          _way([(300, -400), (300, 0), (300, 400)]),
        ]),
        _p(100),
        0,
      );
      expect(north(line.last), closeTo(300, 3));
    });
  });

  test('free drive: signs round the bend of the road count, those straight on do not', () async {
    final roads = _way(_bend);
    final way = WayWatch(
      OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      () {},
      run: (_) async => likelyWay(_set([roads]), _p(100), 0),
      files: () async => const [],
    );
    way.feedFree(_p(100), 0);
    // The roads are looked up in the background.
    for (var i = 0; i < 50 && way.busy; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    way.feedFree(_p(114), 0);
    expect(way.ahead(_p(560, 300), 90), closeTo(445 + 230, 40));
    expect(way.holds(_p(620, 0), 0), isFalse);
    expect(way.holds(_p(114, 0), 180), isFalse);
  });

  test('a sign said again within this distance is the same one', () {
    expect(repeatWithin(14), 50);
    expect(repeatWithin(33), closeTo(116, 1));
  });
}
