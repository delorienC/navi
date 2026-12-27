import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'error_trace.dart';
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
  final Uint8List _packedHead;
  final ByteData _index;
  final int _count, _body;

  RoadPack._(this._file, this._packedHead, this._index, this._count, this._body);

  // Unpacked when it is needed: all names of a state take the phone a while,
  // and most states on the phone lie off the way.
  late final _head = jsonDecode(utf8.decode(zlib.decode(_packedHead))) as Map<String, dynamic>;

  /// False if the file is ours but damaged.
  late final bool sound = () {
    try {
      return date.isNotEmpty;
    } catch (e) {
      ErrorTrace.note('road file head', e);
      return false;
    }
  }();

  /// Day of the OpenStreetMap data.
  late final date = _head['date'] as String;

  static const _magic = 'NAVIRD02';

  /// Null if there is no such file or it is not one of ours.
  static RoadPack? open(String path) {
    RandomAccessFile? f;
    try {
      f = File(path).openSync();
      if (ascii.decode(f.readSync(8)) != _magic) throw const FormatException('no road pack');
      final headLength = _u32(f.readSync(4));
      final head = f.readSync(headLength);
      final count = _u32(f.readSync(4));
      // Checked before reading: a damaged number must not reserve gigabytes.
      if (count * 16 > f.lengthSync() - f.positionSync()) throw const FormatException('index cut off');
      final index = f.readSync(count * 16);
      return RoadPack._(f, head, ByteData.sublistView(index), count, 16 + headLength + count * 16);
    } catch (e) {
      ErrorTrace.note('road file', e);
      f?.closeSync();
      return null;
    }
  }

  static int _u32(Uint8List b) => ByteData.sublistView(b).getUint32(0, Endian.little);

  void close() => _file.closeSync();

  /// The place of [key] in the index, or -1.
  int _find(String key) {
    final p = key.split('_');
    return find(int.parse(p[0]), int.parse(p[1]));
  }

  /// The place of the cell in row [y] and column [x] in the index, or -1.
  int find(int y, int x) {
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
  late final tags = [for (final t in _head['tags'] as List) (t as Map).cast<String, String>()];
  late final names = (_head['names'] as List).cast<String>();

  /// The unpacked bytes of the cell [key] (layout: tool/build_roads.py), for
  /// reading many cells fast; null if it is not in the file.
  Uint8List? raw(String key) {
    final i = _find(key);
    return i < 0 ? null : rawAt(i);
  }

  /// The same for the place [i] of the index.
  Uint8List rawAt(int i) {
    final at = _index.getUint32(i * 16 + 8, Endian.little), length = _index.getUint32(i * 16 + 12, Endian.little);
    _file.setPositionSync(_body + at);
    final cell = zlib.decode(_file.readSync(length));
    return cell is Uint8List ? cell : Uint8List.fromList(cell);
  }

  /// The roads of the cell [key]; null if it is not in the file.
  @override
  PackCell? cell(String key) {
    final bytes = raw(key);
    if (bytes == null) return null;
    final r = _Reader(bytes);
    return (
      ways: _ways(r),
      rules: List.generate(
        r.number(),
        (_) => (from: r.number(), to: r.number(), only: r.number() == 1, via: r.point()),
      ),
      closed: List.generate(r.number(), (_) => r.point()),
    );
  }

  List<RawWay> _ways(_Reader r) {
    var id = 0;
    return List.generate(r.number(), (_) => _way(r, id += r.number()));
  }

  RawWay _way(_Reader r, int id) {
    final tags = this.tags[r.number()], name = names[r.number()], ref = names[r.number()];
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
