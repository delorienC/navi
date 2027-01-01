import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/provided_signs.dart';
import 'package:navi/logic/way_ahead.dart';
import 'package:navi/services/osm_points.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/route_speed_limits.dart';

import 'support/fakes.dart';

/// North on 10.0 from 50.0; one metre is [_m] degrees.
const _m = 1 / 111195;
LatLng _at(double metres, [double aside = 0]) => LatLng(50 + metres * _m, 10 + aside * _m / 0.6428);

/// The file as tool/build_points.py writes it.
OsmPoints _points(List<(int, LatLng)> places, {String magic = 'NAVIPNT2'}) {
  final squares = <int, List<int>>{};
  for (final (kind, p) in places) {
    final lat = (p.latitude * 1e5).round(), lon = (p.longitude * 1e5).round();
    (squares[lat ~/ 1000 * 2000 + lon ~/ 1000] ??= []).add(kind * 1000000 + lat % 1000 * 1000 + lon % 1000);
  }
  final head = BytesBuilder(), body = BytesBuilder();
  void number(int n) {
    while (n >= 0x80) {
      head.addByte(n & 0x7F | 0x80);
      n >>= 7;
    }
    head.addByte(n);
  }

  var last = 0;
  for (final s in squares.keys.toList()..sort()) {
    number(s - last);
    number(squares[s]!.length);
    last = s;
    for (final v in squares[s]!) {
      body.add([v & 0xFF, v >> 8 & 0xFF, v >> 16]);
    }
  }
  final count = ByteData(4)..setUint32(0, squares.length, Endian.little);
  final file = [...ascii.encode(magic), ...count.buffer.asUint8List(), ...head.toBytes(), ...body.toBytes()];
  return OsmPoints(open: () async => ByteData.sublistView(Uint8List.fromList(file)));
}

Future<RouteSpeedLimits> _limits(List<(double, double, String)> roads) async {
  final limits = RouteSpeedLimits(
    [_at(0), _at(3000)],
    service: OverpassService(
      client: MockClient(
        (_) async => jsonResponse({
          'elements': [
            for (final (i, (from, to, max)) in roads.indexed)
              {
                'type': 'way',
                'id': i + 1,
                'tags': {'highway': 'primary', 'maxspeed': max},
                'geometry': [
                  for (var m = from; m <= to; m += 50) {'lat': _at(m).latitude, 'lon': 10.0},
                ],
              },
          ],
        }),
      ),
    ),
  );
  await limits.load();
  return limits;
}

void main() {
  final way = WayAhead([_at(0), _at(3000)]);
  final key = Object();

  Future<ProvidedSigns> look(List<(int, LatLng)> places, {RouteSpeedLimits? limits, double along = 0}) async {
    final points = _points(places);
    await points.load();
    return ProvidedSigns(points)..feed(way, along, _at(along), key, limits);
  }

  List<(Object?, int)> shown(
    ProvidedSigns p,
    double along, {
    List<LatLng> limits = const [],
    List<RoadSign> signs = const [],
  }) => [
    for (final s in p.shown(way, along, ownLimits: limits, ownSigns: signs))
      (s.kind ?? s.kmh, (way.along(s.at, null)! / 10).round() * 10),
  ];

  test('lights and crossings on the way show, those of a road beside it do not', () async {
    final p = await look([(0, _at(200)), (1, _at(300)), (2, _at(400)), (0, _at(250, 15)), (0, _at(900))]);
    expect(shown(p, 0), [(SignKind.trafficLightHere, 200), (SignKind.zebra, 300), (SignKind.railCrossing, 400)]);
  });

  test('a light for the other direction does not show, one for all does', () async {
    const north = 3, east = 6, south = 9, northWest = 14;
    final p = await look([
      (south, _at(100)),
      (north, _at(200)),
      (east, _at(300)),
      (northWest, _at(400)),
      (0, _at(500)),
    ]);
    expect(shown(p, 0).map((s) => s.$2), [200, 400, 500]);
  });

  test('the older file without directions is still read', () async {
    final points = _points([(0, _at(200))], magic: 'NAVIPNT1');
    await points.load();
    final light = points.around(south: 50, west: 10, north: 50.01, east: 10.01).single;
    expect((light.kind, light.bearing), (OsmPointKind.light, null));
  });

  test('two lights of one junction are one, and it stays until 80 m behind the car', () async {
    final p = await look([(0, _at(200)), (0, _at(225))]);
    expect(shown(p, 0), hasLength(1));
    for (var m = 0.0; m <= 270; m += 10) {
      p.feed(way, m, _at(m), key, null);
      expect(shown(p, m), [(SignKind.trafficLightHere, 200)], reason: 'car at $m m');
    }
    p.feed(way, 290, _at(290), key, null);
    expect(shown(p, 290), isEmpty);
  });

  test('at most five places ahead', () async {
    final p = await look([for (var i = 1; i <= 7; i++) (0, _at(i * 80))]);
    expect(shown(p, 0), hasLength(5));
  });

  test('a limit shows where it changes, not the one driven now', () async {
    final limits = await _limits([(0, 200, '100'), (200, 500, '70'), (500, 3000, 'none')]);
    final p = await look(const [], limits: limits);
    expect(shown(p, 0), [(70, 200), (liftSign, 500)]);
  });

  test('a limit stays at its place while the car drives, also where it holds only briefly', () async {
    final limits = await _limits([(0, 200, '100'), (200, 250, '70'), (250, 3000, '50')]);
    final p = await look(const [], limits: limits);
    final before = shown(p, 0);
    expect(before, hasLength(2));
    for (var m = 0.0; m <= 190; m += 7) {
      p.feed(way, m, _at(m), key, limits);
      expect(shown(p, m), before, reason: 'car at $m m');
    }
  });

  test('what the driver said replaces the provided one near it, only of the same kind', () async {
    final limits = await _limits([(0, 200, '100'), (200, 3000, '70')]);
    final p = await look([(0, _at(300))], limits: limits);
    final light = RoadSign(id: 1, kind: SignKind.trafficLightHere, at: _at(330));
    final stop = RoadSign(id: 2, kind: SignKind.stop, at: _at(300));
    expect(shown(p, 0, limits: [_at(320)], signs: [stop]), [(SignKind.trafficLightHere, 300)]);
    expect(shown(p, 0, limits: [_at(380)], signs: [light]), [(70, 200)]);
  });

  test('without the file or with a broken one the map has none', () async {
    for (final open in <Future<ByteData> Function()>[
      () async => throw Exception('no file'),
      () async => ByteData.sublistView(Uint8List.fromList(ascii.encode('NAVIPNT1xxxx'))),
    ]) {
      final points = OsmPoints(open: open);
      await points.load();
      expect(points.ready, isFalse);
      expect(points.around(south: 50, west: 10, north: 50.01, east: 10.01), isEmpty);
    }
  });
}
