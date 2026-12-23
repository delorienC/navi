import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'way_store.dart';

/// "From [from] at [via] not into [to]", or with [only]: nowhere else.
typedef TurnRule = ({int from, int to, bool only, LatLng via});

/// The roads of one map cell. [closed] are points no car gets through (bollards).
typedef PackCell = ({List<RawWay> ways, List<TurnRule> rules, List<LatLng> closed});

/// The roads of a whole region in one file on the phone, made by
/// tool/build_roads.py from OpenStreetMap: limits, names, turn rules. Needs no
/// network and no server. Reads only the cells asked for.
class RoadPack implements RoadCells {
  final RandomAccessFile _file;
  final List<Map<String, String>> _tags;
  final List<String> _names;
  final ByteData _index;
  final int _count, _body;

  /// Day of the OpenStreetMap data.
  final String date;

  RoadPack._(this._file, this._tags, this._names, this._index, this._count, this._body, this.date);

  static const _magic = 'NAVIRD02';

  /// Null if there is no such file or it is not one of ours.
  static RoadPack? open(String path) {
    RandomAccessFile? f;
    try {
      f = File(path).openSync();
      if (ascii.decode(f.readSync(8)) != _magic) throw const FormatException('no road pack');
      final headLength = _u32(f.readSync(4));
      final head = jsonDecode(utf8.decode(zlib.decode(f.readSync(headLength)))) as Map<String, dynamic>;
      final count = _u32(f.readSync(4));
      final index = f.readSync(count * 16);
      return RoadPack._(
          f,
          [for (final t in head['tags'] as List) (t as Map).cast<String, String>()],
          (head['names'] as List).cast<String>(),
          ByteData.sublistView(index),
          count,
          16 + headLength + count * 16,
          head['date'] as String);
    } catch (_) {
      f?.closeSync();
      return null;
    }
  }

  static int _u32(Uint8List b) => ByteData.sublistView(b).getUint32(0, Endian.little);

  void close() => _file.closeSync();

  /// The place of [key] in the index, or -1.
  int _find(String key) {
    final p = key.split('_');
    final y = int.parse(p[0]), x = int.parse(p[1]);
    var lo = 0, hi = _count - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final my = _index.getInt32(mid * 16, Endian.little), mx = _index.getInt32(mid * 16 + 4, Endian.little);
      if (my == y && mx == x) return mid;
      if (my < y || (my == y && mx < x)) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return -1;
  }

  /// True if the file knows all roads of the cell [key] (see WayCells).
  bool has(String key) => _find(key) >= 0;

  /// Tag sets and names that the cells refer to by number.
  List<Map<String, String>> get tags => _tags;
  List<String> get names => _names;

  /// The unpacked bytes of the cell [key] (layout: tool/build_roads.py), for
  /// reading many cells fast; null if it is not in the file.
  List<int>? raw(String key) {
    final i = _find(key);
    if (i < 0) return null;
    _file.setPositionSync(_body + _index.getUint32(i * 16 + 8, Endian.little));
    return zlib.decode(_file.readSync(_index.getUint32(i * 16 + 12, Endian.little)));
  }

  /// The roads of the cell [key]; null if it is not in the file.
  @override
  PackCell? cell(String key) {
    final bytes = raw(key);
    if (bytes == null) return null;
    final r = _Reader(bytes);
    return (
      ways: _ways(r),
      rules: List.generate(r.number(), (_) => (from: r.number(), to: r.number(), only: r.number() == 1, via: r.point())),
      closed: List.generate(r.number(), (_) => r.point()),
    );
  }

  List<RawWay> _ways(_Reader r) {
    var id = 0;
    return List.generate(r.number(), (_) => _way(r, id += r.number()));
  }

  RawWay _way(_Reader r, int id) {
    final tags = _tags[r.number()], name = _names[r.number()], ref = _names[r.number()];
    var lat = 0, lon = 0;
    final points = List.generate(r.number(), (_) {
      lat += r.signed();
      lon += r.signed();
      return LatLng(lat / 1e5, lon / 1e5);
    });
    return RawWay(id, points, tags, name: name, ref: ref);
  }
}

class _Reader {
  final List<int> _b;
  int _i = 0;
  _Reader(this._b);

  int number() {
    var v = 0, shift = 0;
    while (true) {
      final b = _b[_i++];
      v |= (b & 127) << shift;
      if (b < 128) return v;
      shift += 7;
    }
  }

  int signed() {
    final v = number();
    return v.isEven ? v >> 1 : -((v + 1) >> 1);
  }

  LatLng point() {
    final lat = number(), lon = number();
    return LatLng(lat / 1e5, lon / 1e5);
  }
}
