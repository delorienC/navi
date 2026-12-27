import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/speed_way.dart';

import 'speed_fixtures.dart';

void main() {
  test('real A 66 answer is read into ways with limits', () {
    final ways = fixtureWays('overpass_a66.json');
    expect(ways.length, 77);
    final none = ways.firstWhere((w) => w.id == 320591205);
    expect(none.forward, SpeedLimit.none);
    expect(none.direction, WayDirection.forward); // oneway=yes
    expect(ways.firstWhere((w) => w.id == 102345567).forward, const SpeedLimit.kmh(120));
  });

  test('real city answer: 50 km/h and roads without maxspeed', () {
    final ways = fixtureWays('overpass_city.json');
    expect(ways.firstWhere((w) => w.id == 174600937).forward, const SpeedLimit.kmh(50));
    expect(ways.firstWhere((w) => w.id == 1173393286).forward, SpeedLimit.unknown);
  });

  test('forward and backward values and conditional marking', () {
    final w = SpeedWay.fromTags(
      1,
      const [LatLng(50, 8), LatLng(50, 8.001)],
      {'highway': 'primary', 'maxspeed': '70', 'maxspeed:backward': '50'},
    );
    expect(w.forward, const SpeedLimit.kmh(70));
    expect(w.backward, const SpeedLimit.kmh(50));
    final c = SpeedWay.fromTags(
      2,
      const [LatLng(50, 8), LatLng(50, 8.001)],
      {'highway': 'primary', 'maxspeed': '50', 'maxspeed:conditional': '30 @ (22:00-06:00)'},
    );
    expect(c.forward.conditional, isTrue);
    expect(c.forward.showable, isFalse);
  });

  test('direction from oneway, motorway and roundabout rules', () {
    WayDirection dir(Map<String, String> t) =>
        SpeedWay.fromTags(1, const [LatLng(50, 8), LatLng(50, 8.001)], t).direction;
    expect(dir({'highway': 'residential'}), WayDirection.both);
    expect(dir({'highway': 'residential', 'oneway': 'yes'}), WayDirection.forward);
    expect(dir({'highway': 'residential', 'oneway': '-1'}), WayDirection.backward);
    expect(dir({'highway': 'motorway'}), WayDirection.forward);
    expect(dir({'highway': 'motorway', 'oneway': 'no'}), WayDirection.both);
    expect(dir({'highway': 'primary', 'junction': 'roundabout'}), WayDirection.forward);
  });

  test('broken elements are skipped, broken answers throw', () {
    const body =
        '{"elements":[{"type":"way","id":1,"geometry":[{"lat":50,"lon":8}]},'
        '{"type":"node","id":2},{"type":"way","id":3,"geometry":[{"lat":"x"},{"lat":1,"lon":2}]},'
        '{"type":"way","id":4,"tags":{"maxspeed":"30"},"geometry":[{"lat":50,"lon":8},{"lat":50,"lon":8.001}]}]}';
    expect(OverpassService.parse(body).map((w) => w.id), [4]);
    expect(() => OverpassService.parse('not json'), throwsA(isA<OverpassException>()));
    expect(() => OverpassService.parse('[]'), throwsA(isA<OverpassException>()));
    expect(() => OverpassService.parse('{"foo":1}'), throwsA(isA<OverpassException>()));
    expect(() => OverpassService.parse(fixtureText('overpass_runtime_error.html')), throwsA(isA<OverpassException>()));
    expect(
      () => OverpassService.parse('{"elements":[],"remark":"runtime error: Query timed out"}'),
      throwsA(isA<OverpassException>()),
    );
  });

  test('query asks for tags and geometry in map cells, once', () {
    final q = OverpassService.buildCellQuery(const ['5010_573', '5010_574']);
    expect(q, contains('way(50.10000,8.59500,50.11000,8.61000)'));
    expect(q, contains('way(50.10000,8.61000,50.11000,8.62500)'));
    expect(q, contains('[highway]'));
    expect(q, contains('out tags geom'));
    expect(q, contains('[timeout:25]'));
  });
}
