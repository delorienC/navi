import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/services/scenery.dart';

/// A file as tool/build_scenery.py writes it. [land]: what lies at a place.
Uint8List sceneryBytes({List<(LatLng, Land)> land = const [], List<Sight> sights = const []}) {
  final tiles = <int, Uint8List>{};
  for (final (p, kind) in land) {
    final lat = (p.latitude * 1e5).round(), lon = (p.longitude * 1e5).round();
    final tile = tiles[lat ~/ 10000 * 1000 + lon ~/ 10000] ??= Uint8List(500);
    final at = lat % 10000 ~/ 250 * 25 + lon % 10000 ~/ 400, shift = at.isOdd ? 4 : 0;
    tile[at >> 1] = tile[at >> 1] & ~(15 << shift) | kind.index << shift;
  }
  final out = BytesBuilder()..add('NAVISCN1'.codeUnits);
  void number(int n, int bytes) => out.add([for (var i = 0; i < bytes; i++) n >> (8 * i) & 255]);
  number(tiles.length, 4);
  number(sights.length, 4);
  for (final key in tiles.keys.toList()..sort()) {
    number(key, 4);
    out.add(tiles[key]!);
  }
  for (final s in sights) {
    final name = utf8.encode(s.name);
    number(s.kind.index, 1);
    number((s.at.latitude * 1e5).round(), 4);
    number((s.at.longitude * 1e5).round(), 4);
    number(s.from ?? 65535, 2);
    number(s.to ?? 65535, 2);
    number(name.length, 1);
    out.add(name);
  }
  return out.toBytes();
}

/// [kind] beside the straight line from [a] to [b].
List<(LatLng, Land)> landAlong(LatLng a, LatLng b, Land kind) => [
  for (var i = 0; i <= 200; i++)
    (
      LatLng(a.latitude + (b.latitude - a.latitude) * i / 200, a.longitude + (b.longitude - a.longitude) * i / 200),
      kind,
    ),
];

Sight view(LatLng at, {String name = '', int? from, int? to}) => Sight(SightKind.view, at, name, from, to);
