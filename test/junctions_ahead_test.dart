import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/junctions_ahead.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/way_ahead.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/speed_way.dart';

import 'support/fakes.dart';
import 'support/known_roads.dart';
import 'support/north_drive.dart';

const _m = 1 / 111195;
LatLng _p(double north, [double east = 0]) => LatLng(50 + north * _m, 10 + east * _m / 0.6428);

SpeedWay _road(int id, List<LatLng> line, [Map<String, String> tags = const {'highway': 'residential'}]) =>
    SpeedWay.fromTags(id, line, tags);

/// North on 10.0, cut at 300 as OpenStreetMap does.
final _own = [
  _road(1, [_p(0), _p(300)], const {'highway': 'primary'}),
  _road(2, [_p(300), _p(500), _p(1000)], const {'highway': 'primary'}),
];
final _way = WayAhead([_p(0), _p(1000)]);

double? _place(SignKind k, double said, List<SpeedWay> side, {WayAhead? way}) {
  final spot = JunctionsAhead.place(k, _p(said), way ?? _way, [..._own, ...side]);
  return spot == null ? null : ((spot.at.latitude - 50) / _m).roundToDouble();
}

void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  TestWidgetsFlutterBinding.ensureInitialized();
  final right = _road(3, [_p(500), _p(500, 80)]), left = _road(4, [_p(520, -80), _p(520)]);

  test('the sign goes just before the next junction, on the right or on the left', () {
    expect(_place(SignKind.priority, 300, [right]), 488);
    expect(_place(SignKind.priorityRoad, 430, [left]), 508);
    expect(
      _place(SignKind.giveWay, 430, [
        _road(5, [_p(500, -90), _p(500), _p(500, 90)]),
      ]),
      488,
    );
  });

  test('where the own road is only cut in two, is no junction; nor is a yard or a road beside it', () {
    expect(_place(SignKind.priority, 200, []), isNull);
    expect(
      _place(SignKind.priority, 400, [
        _road(6, [_p(500), _p(500, 80)], const {'highway': 'service'}),
      ]),
      isNull,
    );
    expect(
      _place(SignKind.priority, 400, [
        _road(7, [_p(500, 12), _p(500, 80)]),
      ]),
      isNull,
    );
  });

  test('too far away, or another sign: it stays where it was said', () {
    expect(_place(SignKind.giveWay, 300, [right]), isNull);
    expect(_place(SignKind.priority, 200, [right]), isNull);
    expect(_place(SignKind.stop, 480, [right]), isNull);
  });

  test('the priority road said just behind the junction means that one', () {
    expect(_place(SignKind.priorityRoad, 525, [right]), 488);
    expect(_place(SignKind.giveWay, 525, [right]), isNull);
  });

  test('give way where the way turns off at the junction: the sign keeps the direction driven before', () {
    final turning = WayAhead([_p(0), _p(500), _p(500, 300)]);
    final spot = JunctionsAhead.place(SignKind.giveWay, _p(440), turning, [
      _own.first,
      _road(5, [_p(500, -300), _p(500), _p(500, 300)]),
    ])!;
    expect(turning.along(spot.at, spot.bearing), closeTo(488, 1));
    expect(spot.bearing, closeTo(0, 1));
  });

  group('said while driving', () {
    Map<String, Object> osm(int id, List<LatLng> line, String kind) => {
      'type': 'way',
      'id': id,
      'tags': {'highway': kind},
      'geometry': [
        for (final p in line) {'lat': p.latitude, 'lon': p.longitude},
      ],
    };
    final service = OverpassService(
      client: MockClient(
        (_) async => jsonResponse({
          'elements': [
            osm(1, [_p(-500), _p(700), _p(760), _p(3000)], 'primary'),
            osm(2, [_p(700), _p(700, 90)], 'residential'),
            osm(3, [_p(760), _p(760, -90)], 'residential'),
          ],
        }),
      ),
    );

    List<double> at(NaviController c) => [for (final s in c.game.signs) ((s.at.latitude - 50) / _m).roundToDouble()];

    test('at the junction, once also on the next drive, and each junction has its own', () {
      northDrive((c, d, a) {
        c.mic.enable();
        a.flushMicrotasks();
        d.to(620);
        c.mic.handle('Vorfahrt');
        a.flushMicrotasks();
        expect(at(c), [closeTo(688, 2)]);
        d.to(720);
        c.mic.handle('Vorfahrt');
        a.flushMicrotasks();
        expect(at(c), [closeTo(688, 2), closeTo(748, 2)]);
        d.to(1500);
        d.restart();
        d.to(560);
        c.mic.handle('Vorfahrt');
        a.flushMicrotasks();
        expect(at(c), hasLength(2));
      }, overpass: service);
    });

    test('one saved earlier where it was said moves to its junction, no second one', () {
      northDrive((c, d, a) {
        c.mic.enable();
        a.flushMicrotasks();
        d.to(600);
        c.game.add([SignKind.priority], _p(590), 0);
        a.flushMicrotasks();
        c.mic.handle('Vorfahrt');
        a.flushMicrotasks();
        expect(at(c), [closeTo(688, 2)]);
      }, overpass: service);
    });

    test('metres the driver says count exactly, other signs stay at the place', () {
      northDrive((c, d, a) {
        c.mic.enable();
        a.flushMicrotasks();
        d.to(620);
        c.mic.handle('Vorfahrt minus 100');
        a.flushMicrotasks();
        expect(at(c), [closeTo(520, 25)]);
        c.mic.handle('Stopp, Vorfahrt achten');
        a.flushMicrotasks();
        expect(at(c).skip(1), [closeTo(620, 25), closeTo(688, 2)]);
      }, overpass: service);
    });
  });
}
