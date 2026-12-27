import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../route_scenes.dart';

/// The land in a cell of about 280 m (the order of tool/build_scenery.py).
enum Land { open, forest, vineyard, water, meadow, built, industry, scenic }

/// A place of the file; [from] to [to], clockwise: where its view opens to.
class Sight {
  final SightKind kind;
  final LatLng at;
  final int? from, to;
  final String name;
  const Sight(this.kind, this.at, this.name, [this.from, this.to]);

  /// Whether the view opens to [azimuth]; false if that is not known.
  bool faces(double azimuth) {
    final a = from, b = to;
    if (a == null || b == null) return false;
    return (azimuth - a) % 360 <= (b - a == 360 ? 360 : (b - a) % 360);
  }
}

/// Land and sights of the whole country, from a file in the app made by
/// tool/build_scenery.py (format there).
class Scenery {
  static const asset = 'assets/roads/scenery.bin';
  static const _magic = 'NAVISCN1', _tile = 500;
  static Future<Uint8List?>? _file;

  /// Read once from the app; null without the file. Tests set [override].
  static Uint8List? override;
  static Future<Uint8List?> bytes() async => override ?? await (_file ??= _read());

  static Future<Uint8List?> _read() async {
    try {
      final data = await rootBundle.load(asset);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      // an app without the file offers no sights
      return null;
    }
  }

  final Uint8List _b;
  final _tiles = <int, int>{}; // where the cells of a tile begin
  final _sights = <int, List<Sight>>{};

  /// Reads [_b]; throws if it is not such a file. The places are read inside
  /// the box only.
  Scenery(this._b, {double south = -90, double west = -180, double north = 90, double east = 180}) {
    if (String.fromCharCodes(_b.take(8)) != _magic) throw const FormatException('no scenery');
    final d = ByteData.sublistView(_b);
    var i = 16;
    for (var n = d.getUint32(8, Endian.little); n > 0; n--) {
      _tiles[d.getUint32(i, Endian.little)] = i + 4;
      i += 4 + _tile;
    }
    for (var n = d.getUint32(12, Endian.little); n > 0; n--) {
      final lat = d.getInt32(i + 1, Endian.little) / 1e5, lon = d.getInt32(i + 5, Endian.little) / 1e5;
      final length = _b[i + 13];
      if (lat >= south && lat <= north && lon >= west && lon <= east) {
        final from = d.getUint16(i + 9, Endian.little), to = d.getUint16(i + 11, Endian.little);
        final known = from != 65535;
        (_sights[_key(lat, lon)] ??= []).add(
          Sight(
            SightKind.values[_b[i]],
            LatLng(lat, lon),
            utf8.decode(Uint8List.sublistView(_b, i + 14, i + 14 + length), allowMalformed: true),
            known ? from : null,
            known ? to : null,
          ),
        );
      }
      i += 14 + length;
    }
  }

  static int _key(double lat, double lon) => (lat * 10).floor() * 1000 + (lon * 10).floor();

  Iterable<Sight> get sights => _sights.values.expand((s) => s);

  /// The land at a place in 1e-5 degrees.
  Land land(int lat, int lon) {
    final tile = _tiles[lat ~/ 10000 * 1000 + lon ~/ 10000];
    if (tile == null) return Land.open;
    final at = lat % 10000 ~/ 250 * 25 + lon % 10000 ~/ 400;
    return Land.values[_b[tile + (at >> 1)] >> (at.isOdd ? 4 : 0) & 7];
  }
}
