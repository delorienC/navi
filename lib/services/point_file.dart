import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

/// A place of a [PointFile]; what [kind] means depends on the file.
typedef FilePoint = ({int kind, LatLng at});

/// Places of the whole country from a file in the app, in the format that
/// tool/build_points.py describes; its first eight letters are one of [magics].
class PointFile {
  final Set<String> magics;
  final Future<ByteData> Function() _open;
  Future<void>? _loading;
  Uint8List _bytes = Uint8List(0);

  /// The square -> where its places begin in the file and how many they are.
  final _squares = <int, (int, int)>{};

  PointFile(String asset, this.magics, {Future<ByteData> Function()? open})
    : _open = open ?? (() => rootBundle.load(asset));

  bool get ready => _squares.isNotEmpty;

  /// Reads the file once; without it there are no places.
  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    try {
      final data = await _open();
      final b = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      if (!magics.contains(String.fromCharCodes(b.take(8)))) return;
      var i = 12;
      int number() {
        var n = 0, shift = 0;
        while (b[i] >= 0x80) {
          n |= (b[i++] & 0x7F) << shift;
          shift += 7;
        }
        return n | b[i++] << shift;
      }

      final found = <int, (int, int)>{};
      var square = 0, before = 0;
      for (var left = data.getUint32(8, Endian.little); left > 0; left--) {
        square += number();
        final many = number();
        found[square] = (before, many);
        before += many;
      }
      if (i + before * 3 != b.length) return;
      _bytes = Uint8List.sublistView(b, i);
      _squares.addAll(found);
    } catch (_) {
      // The app is as it was before.
    }
  }

  /// The places in the squares that the box touches.
  List<FilePoint> around({required double south, required double west, required double north, required double east}) {
    final out = <FilePoint>[];
    for (var y = (south * 100).floor(); y <= (north * 100).floor(); y++) {
      for (var x = (west * 100).floor(); x <= (east * 100).floor(); x++) {
        final (from, many) = _squares[y * 2000 + x] ?? (0, 0);
        for (var n = from; n < from + many; n++) {
          final v = _bytes[n * 3] | _bytes[n * 3 + 1] << 8 | _bytes[n * 3 + 2] << 16;
          final place = v % 1000000;
          out.add((kind: v ~/ 1000000, at: LatLng((y * 1000 + place ~/ 1000) / 1e5, (x * 1000 + place % 1000) / 1e5)));
        }
      }
    }
    return out;
  }
}
