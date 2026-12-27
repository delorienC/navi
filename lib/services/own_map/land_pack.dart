import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// What is on the map, in the order it is drawn.
enum MapKind {
  built,
  industry,
  green,
  forest,
  water,
  stream,
  river,
  rail, //
  service,
  street,
  tertiary,
  secondary,
  primary,
  trunk,
  motorway;

  bool get isArea => index <= water.index;
  bool get isRoad => index >= service.index;
}

enum PlaceKind { city, town, village, suburb, hamlet }

/// One thing of a tile: its lines are x, y, x, y … in units of the tile.
typedef LandShape = ({MapKind kind, String name, List<Int32List> lines});
typedef LandPlace = ({PlaceKind kind, String name, int x, int y});
typedef LandTile = ({List<LandShape> shapes, List<LandPlace> places});

/// The land, the water, the railways, the big roads and the places of a state,
/// in one file made by tool/build_map.py (format there). Reads only the tiles
/// asked for.
class LandPack {
  /// A tile is this many units wide.
  static const extent = 4096;

  /// The zoom levels in the file.
  static const levels = [6, 9, 12];
  static const _magic = 'NAVILND1';

  /// The numbers of the kinds in the file.
  static const _kinds = [
    MapKind.built, MapKind.industry, MapKind.forest, MapKind.green, MapKind.water, MapKind.river, MapKind.stream, //
    MapKind.rail, MapKind.motorway, MapKind.trunk, MapKind.primary, MapKind.secondary, MapKind.tertiary,
  ];

  final RandomAccessFile _file;
  final ByteData _index;
  final int _count, _body;
  LandPack._(this._file, this._index, this._count, this._body);

  /// Null if there is no such file or it is not one of ours.
  static LandPack? open(String path) {
    RandomAccessFile? f;
    try {
      f = File(path).openSync();
      if (ascii.decode(f.readSync(8)) != _magic) throw const FormatException('no land pack');
      int u32() => ByteData.sublistView(f!.readSync(4)).getUint32(0, Endian.little);
      final head = u32();
      f.setPositionSync(12 + head);
      final count = u32(), index = f.readSync(count * 20);
      if (index.length != count * 20) throw const FormatException('cut off');
      return LandPack._(f, ByteData.sublistView(index), count, 16 + head + count * 20);
    } catch (_) {
      f?.closeSync();
      return null;
    }
  }

  void close() => _file.closeSync();

  int _at(int i, int field) => _index.getUint32(i * 20 + field * 4, Endian.little);

  /// All tiles of a zoom level.
  Iterable<(int, int)> tilesAt(int zoom) => [
    for (var i = 0; i < _count; i++)
      if (_at(i, 0) == zoom) (_at(i, 1), _at(i, 2)),
  ];

  LandTile? tile(int zoom, int x, int y) {
    var lo = 0, hi = _count - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      var way = _at(mid, 0) - zoom;
      if (way == 0) way = _at(mid, 1) - x;
      if (way == 0) way = _at(mid, 2) - y;
      if (way == 0) {
        _file.setPositionSync(_body + _at(mid, 3));
        return _read(zlib.decode(_file.readSync(_at(mid, 4))));
      }
      way < 0 ? lo = mid + 1 : hi = mid - 1;
    }
    return null;
  }

  static LandTile _read(List<int> b) {
    var i = 0;
    int number() {
      var v = 0, shift = 0;
      while (true) {
        final n = b[i++];
        v |= (n & 127) << shift;
        if (n < 128) return v;
        shift += 7;
      }
    }

    int signed() {
      final v = number();
      return v.isEven ? v >> 1 : -((v + 1) >> 1);
    }

    String text() {
      final n = number();
      i += n;
      return n == 0 ? '' : utf8.decode(b.sublist(i - n, i), allowMalformed: true);
    }

    final shapes = List.generate(number(), (_) {
      final kind = _kinds[number()], name = text();
      return (
        kind: kind,
        name: name,
        lines: List.generate(number(), (_) {
          final n = number(), line = Int32List(n * 2);
          var x = 0, y = 0;
          for (var k = 0; k < n; k++) {
            line[k * 2] = x += signed();
            line[k * 2 + 1] = y += signed();
          }
          return line;
        }),
      );
    });
    final places = List.generate(
      number(),
      (_) => (kind: PlaceKind.values[number()], name: text(), x: number(), y: number()),
    );
    return (shapes: shapes, places: places);
  }
}
