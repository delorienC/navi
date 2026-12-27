import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:navi/services/own_map/land_pack.dart';

/// A thing on a tile: the number of its kind in the file, its name, its lines.
typedef TestShape = (int kind, String name, List<List<(int, int)>> lines);
typedef TestPlace = (PlaceKind kind, String name, int x, int y);

const water = 4, river = 5, motorway = 8;

/// Writes a land file (format: tool/build_map.py) with [tiles] by zoom, x, y.
void writeLand(String path, Map<(int, int, int), (List<TestShape>, List<TestPlace>)> tiles) {
  List<int> number(int v) => v < 128 ? [v] : [v & 127 | 128, ...number(v >> 7)];
  List<int> signed(int v) => number(v >= 0 ? v * 2 : -v * 2 - 1);
  List<int> text(String s) => [...number(utf8.encode(s).length), ...utf8.encode(s)];
  List<int> u32(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
  final keys = tiles.keys.toList()
    ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : (a.$2 != b.$2 ? a.$2 - b.$2 : a.$3 - b.$3));
  final index = <int>[], body = <int>[];
  for (final key in keys) {
    final (shapes, places) = tiles[key]!;
    final out = <int>[...number(shapes.length)];
    for (final (kind, name, lines) in shapes) {
      out.addAll([...number(kind), ...text(name), ...number(lines.length)]);
      for (final line in lines) {
        out.addAll(number(line.length));
        var (x, y) = (0, 0);
        for (final p in line) {
          out.addAll([...signed(p.$1 - x), ...signed(p.$2 - y)]);
          (x, y) = p;
        }
      }
    }
    out.addAll(number(places.length));
    for (final (kind, name, x, y) in places) {
      out.addAll([...number(kind.index), ...text(name), ...number(x), ...number(y)]);
    }
    final packed = zlib.encode(out);
    index.addAll([...u32(key.$1), ...u32(key.$2), ...u32(key.$3), ...u32(body.length), ...u32(packed.length)]);
    body.addAll(packed);
  }
  final head = zlib.encode(utf8.encode('{"date":"2026-12-23"}'));
  File(path).writeAsBytesSync([
    ...ascii.encode('NAVILND1'),
    ...u32(head.length),
    ...head,
    ...u32(keys.length),
    ...index,
    ...body,
  ]);
}
