import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/speed_way.dart';

import 'speed_fixtures.dart';

SpeedWay road(int id, double lat, Map<String, String> tags, {bool west2east = true}) {
  final pts = [for (var i = 0; i <= 10; i++) LatLng(lat, 8 + i * 0.0005)];
  return SpeedWay.fromTags(id, west2east ? pts : pts.reversed.toList(), tags);
}

/// A vertex of [way] and the heading of the segment that starts there.
(LatLng, double) onWay(SpeedWay way, int i) => (way.points[i], bearingDegrees(way.points[i], way.points[i + 1]));

void main() {
  const mid = LatLng(50.0, 8.0025);
  const eastWest = {'highway': 'primary', 'maxspeed': '70', 'maxspeed:backward': '50'};

  test('direction decides between forward and backward limit', () {
    final index = SpeedWayIndex()..addAll([road(1, 50.0, eastWest)]);
    expect(index.match(mid, 90)!.limit, const SpeedLimit.kmh(70));
    expect(index.match(mid, 270)!.limit, const SpeedLimit.kmh(50));
    expect(index.match(mid, 120)!.limit, const SpeedLimit.kmh(70));
  });

  test('a crossing road in a right angle does not match', () {
    final index = SpeedWayIndex()..addAll([road(1, 50.0, eastWest)]);
    expect(index.match(mid, 0), isNull);
    expect(index.match(mid, 180), isNull);
  });

  test('without a heading, differing limits give unknown, equal ones stay', () {
    final index = SpeedWayIndex()..addAll([road(1, 50.0, eastWest)]);
    expect(index.match(mid, null)!.limit, SpeedLimit.unknown);
    final same = SpeedWayIndex()
      ..addAll([
        road(2, 50.0, {'highway': 'primary', 'maxspeed': '50'}),
      ]);
    expect(same.match(mid, null)!.limit, const SpeedLimit.kmh(50));
  });

  test('too far away: no way, so nothing to show', () {
    final index = SpeedWayIndex()..addAll([road(1, 50.0, eastWest)]);
    expect(index.match(const LatLng(50.0004, 8.0025), 90), isNull); // about 44 m
    expect(index.match(const LatLng(50.0002, 8.0025), 90), isNotNull); // about 22 m
  });

  test('oneway roads are only matched in their direction', () {
    final index = SpeedWayIndex()
      ..addAll([
        road(1, 50.0, {'highway': 'residential', 'oneway': 'yes', 'maxspeed': '30'}),
      ]);
    expect(index.match(mid, 90)!.limit, const SpeedLimit.kmh(30));
    expect(index.match(mid, 270), isNull);
  });

  test('parallel carriageway in the other direction is ignored', () {
    final index = SpeedWayIndex()
      ..addAll([
        road(1, 50.0, {'highway': 'motorway', 'maxspeed': '120'}),
        road(2, 50.00012, {'highway': 'motorway', 'maxspeed': '80'}, west2east: false),
      ]);
    // 13 m north of road 1, closer to road 2 but heading east.
    expect(index.match(const LatLng(50.0001, 8.0025), 90)!.way.id, 1);
    expect(index.match(const LatLng(50.0001, 8.0025), 270)!.way.id, 2);
  });

  test('a road without maxspeed hides a tagged parallel road', () {
    final index = SpeedWayIndex()
      ..addAll([
        road(1, 50.0, {'highway': 'residential'}),
        road(2, 50.00015, {'highway': 'residential', 'maxspeed': '30'}),
      ]);
    expect(index.match(const LatLng(50.00003, 8.0025), 90)!.limit, SpeedLimit.unknown);
  });

  test('the previous way is kept while another is only slightly closer', () {
    final index = SpeedWayIndex()
      ..addAll([
        road(1, 50.0, {'highway': 'primary', 'maxspeed': '100'}),
        road(2, 50.00012, {'highway': 'primary', 'maxspeed': '50'}),
      ]);
    const p = LatLng(50.00007, 8.0025); // 8 m from road 1, 6 m from road 2
    expect(index.match(p, 90)!.way.id, 2);
    expect(index.match(p, 90, prefer: road(1, 50.0, const {'highway': 'primary'}))!.way.id, 1);
    const far = LatLng(50.0, 8.0025); // on road 1: road 2 is 13 m away, more than the margin
    expect(index.match(far, 90, prefer: road(2, 50.00012, const {'highway': 'primary'}))!.way.id, 1);
  });

  group('with real A 66 data', () {
    final ways = fixtureWays('overpass_a66.json');
    final index = SpeedWayIndex()..addAll(ways);
    SpeedWay byId(int id) => ways.firstWhere((w) => w.id == id);

    test('on the carriageway without limit', () {
      final (p, h) = onWay(byId(320591205), 1);
      final m = index.match(p, h)!;
      expect(m.way.id, 320591205);
      expect(m.limit, SpeedLimit.none);
    });

    test('on the parallel road 20 m away the nearer way wins', () {
      final (p, h) = onWay(byId(102345567), 1);
      final m = index.match(p, h)!;
      expect(m.way.id, 102345567);
      expect(m.limit, const SpeedLimit.kmh(120));
    });

    test('every point of the route lies within reach of a mapped way', () {
      for (final p in a66Route()) {
        final m = index.match(p, null);
        expect(m, isNotNull, reason: '$p');
      }
    });
  });

  group('with real city data', () {
    final ways = fixtureWays('overpass_city.json');
    final index = SpeedWayIndex()..addAll(ways);

    test('a one-way 50 km/h street', () {
      final way = ways.firstWhere((w) => w.id == 174600937);
      final (p, h) = onWay(way, 0);
      expect(index.match(p, h)!.limit, const SpeedLimit.kmh(50));
      expect(index.match(p, (h + 180) % 360)?.way.id, isNot(174600937));
    });

    test('a road without maxspeed gives unknown', () {
      final way = ways.firstWhere((w) => w.id == 4515645);
      final (p, h) = onWay(way, 0);
      expect(index.match(p, h)!.limit, SpeedLimit.unknown);
    });
  });
}
