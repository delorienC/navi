import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/game/sign_spots.dart';
import 'package:navi/logic/way_ahead.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/widgets/map_signs.dart';

import 'support/north_drive.dart';

const _m = 1 / 111195.0;
LatLng _p(double north, double east) => LatLng(50 + north * _m, 10 + east * _m / 0.6428);

/// North over a bridge, round to the right in a loop, and west under the bridge.
final _line = [
  for (final (n, e) in const [(0.0, 0.0), (400.0, 0.0), (500.0, 100.0), (400.0, 200.0), (300.0, 200.0), (200.0, 100.0)])
    _p(n, e),
  _p(200, -900),
];

RoadSign _sign(int id, double north, double east, double bearing) =>
    RoadSign(id: id, kind: SignKind.values[id], at: _p(north, east), bearing: bearing);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a way with a loop', () {
    final way = WayAhead(_line);
    SignOnWay from(double along) => (at, bearing) {
      final m = way.along(at, bearing);
      return m == null ? null : m - along;
    };

    test('a sign under the bridge comes after the loop, not now', () {
      final under = _sign(1, 200, -60, 270);
      final at = way.pointAt(180);
      expect(distanceMeters(at, under.at), lessThan(100));
      expect(signSpotsNear([under], at, 0, onWay: from(180)), isEmpty);
      final later = signSpotsNear([under], way.pointAt(900), 270, onWay: from(900)).single;
      expect(later.meters, lessThan(400));
      expect(later.behind, isFalse);
    });

    test('a sign on the loop is ahead although it points another way', () {
      final spot = signSpotsNear([_sign(1, 350, 200, 180)], way.pointAt(350), 0, onWay: from(350)).single;
      expect(spot.meters, inInclusiveRange(300, 450));
    });

    test('a passed sign is gone, also when the way comes near it again', () {
      expect(signSpotsNear([_sign(1, 150, 0, 0)], way.pointAt(400), 0, onWay: from(400)), isEmpty);
    });

    test('where the way crosses itself the direction of the sign decides', () {
      expect(way.along(_p(203, 3), 0), closeTo(203, 5));
      expect(way.along(_p(197, 3), 270), greaterThan(800));
    });
  });

  test('of a line only the part not driven is left', () {
    final line = [_p(0, 0), _p(100, 0), _p(200, 0)], lengths = cumulativeDistances(line);
    expect(restOfLine(line, lengths, -5), line);
    final rest = restOfLine(line, lengths, 150);
    expect(rest, hasLength(2));
    expect(distanceMeters(rest.first, _p(150, 0)), lessThan(1));
    expect(restOfLine(line, lengths, 50), hasLength(3));
    expect(restOfLine(line, lengths, 500), [line.last]);
  });

  test('a passed sign leaves the map', () {
    northDrive((c, d, a) {
      c.game.insert(SignKind.noOvertaking, NorthDrive.at(700), 0);
      bool shown() => mapSigns(c).any((s) => s.kind == SignKind.noOvertaking);
      d.to(600);
      expect(shown(), isTrue);
      d.to(740);
      expect(shown(), isFalse);
    });
  });
}
