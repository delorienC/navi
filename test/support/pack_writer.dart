import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

const _north = 50.005, _east = 9.0075;
const _perMetreNorth = 1 / 111195.0;
final _perMetreEast = _perMetreNorth / math.cos(50 * math.pi / 180);

/// The place [n] metres north and [e] metres east of the middle of the map.
LatLng at(num n, num e) => LatLng(_north + n * _perMetreNorth, _east + e * _perMetreEast);

(int, int) _unit(LatLng p) => ((p.latitude * 1e5).round(), (p.longitude * 1e5).round());

/// A road through [points] (metres north and east).
class TestWay {
  final int id;
  final List<(num, num)> points;
  final Map<String, String> tags;
  final String name, ref;
  const TestWay(this.id, this.points, {this.tags = const {'highway': 'secondary'}, this.name = '', this.ref = ''});
}

List<int> _var(int v) {
  final out = <int>[];
  while (v > 127) {
    out.add(v & 127 | 128);
    v >>= 7;
  }
  return out..add(v);
}

int _zig(int v) => v >= 0 ? v * 2 : -v * 2 - 1;
List<int> _u32(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
List<int> _i32(int v) => (ByteData(4)..setInt32(0, v, Endian.little)).buffer.asUint8List();

/// Writes a road file (format: tool/build_roads.py) that covers about 12 km by
/// 12 km around [at] (0, 0).
void writePack(
  String path,
  List<TestWay> ways, {
  List<(int, int, bool, (num, num))> rules = const [],
  List<(num, num)> closed = const [],
  String date = '2026-12-23',
  (int, int) columns = (595, 606),
}) {
  (int, int) cellOf(LatLng p) => ((p.latitude / 0.01).floor(), (p.longitude / 0.015).floor());
  final tags = <String>[], names = <String>[''];
  int number(List<String> list, String v) {
    if (!list.contains(v)) list.add(v);
    return list.indexOf(v);
  }

  final sorted = [...ways]..sort((a, b) => a.id.compareTo(b.id));
  final inCell = <(int, int), List<TestWay>>{};
  for (final w in sorted) {
    final touched = <(int, int)>{};
    for (var i = 0; i < w.points.length; i++) {
      final b = w.points[i], a = w.points[i == 0 ? 0 : i - 1];
      for (var k = 0; k <= 20; k++) {
        touched.add(cellOf(at(a.$1 + (b.$1 - a.$1) * k / 20, a.$2 + (b.$2 - a.$2) * k / 20)));
      }
    }
    for (final c in touched) {
      (inCell[c] ??= []).add(w);
    }
  }
  final body = <int>[], index = <int>[];
  var count = 0;
  for (var y = 4995; y <= 5006; y++) {
    for (var x = columns.$1; x <= columns.$2; x++) {
      final here = inCell[(y, x)] ?? const <TestWay>[];
      final cell = <int>[..._var(here.length)];
      var last = 0;
      for (final w in here) {
        cell.addAll([
          ..._var(w.id - last),
          ..._var(number(tags, jsonEncode(w.tags))),
          ..._var(number(names, w.name)),
          ..._var(number(names, w.ref)),
          ..._var(w.points.length),
        ]);
        last = w.id;
        var lat = 0, lon = 0;
        for (final p in w.points) {
          final (a, o) = _unit(at(p.$1, p.$2));
          cell.addAll([..._var(_zig(a - lat)), ..._var(_zig(o - lon))]);
          lat = a;
          lon = o;
        }
      }
      final ruled = [
        for (final r in rules)
          if (cellOf(at(r.$4.$1, r.$4.$2)) == (y, x)) r,
      ];
      cell.addAll(_var(ruled.length));
      for (final (from, to, only, via) in ruled) {
        final (a, o) = _unit(at(via.$1, via.$2));
        cell.addAll([..._var(from), ..._var(to), ..._var(only ? 1 : 0), ..._var(a), ..._var(o)]);
      }
      final shut = [
        for (final c in closed)
          if (cellOf(at(c.$1, c.$2)) == (y, x)) c,
      ];
      cell.addAll(_var(shut.length));
      for (final c in shut) {
        final (a, o) = _unit(at(c.$1, c.$2));
        cell.addAll([..._var(a), ..._var(o)]);
      }
      final packed = zlib.encode(cell);
      index.addAll([..._i32(y), ..._i32(x), ..._u32(body.length), ..._u32(packed.length)]);
      body.addAll(packed);
      count++;
    }
  }
  final head = zlib.encode(
    utf8.encode(
      jsonEncode({
        'date': date,
        'tags': [for (final t in tags) jsonDecode(t)],
        'names': names,
      }),
    ),
  );
  File(
    path,
  ).writeAsBytesSync([...ascii.encode('NAVIRD02'), ..._u32(head.length), ...head, ..._u32(count), ...index, ...body]);
}
