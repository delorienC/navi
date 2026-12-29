import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:navi/services/accident_spots.dart';

/// Places as tool/build_accidents.py writes them.
AccidentSpots accidentSpots(List<LatLng> places) {
  final squares = <int, List<int>>{};
  for (final p in places) {
    final lat = (p.latitude * 1e5).round(), lon = (p.longitude * 1e5).round();
    squares.putIfAbsent(lat ~/ 1000 * 2000 + lon ~/ 1000, () => []).add(lat % 1000 * 1000 + lon % 1000);
  }
  List<int> varint(int n) => [for (; n >= 0x80; n >>= 7) n & 0x7F | 0x80, n];
  final head = <int>[], body = <int>[];
  var last = 0;
  for (final square in squares.keys.toList()..sort()) {
    head.addAll([...varint(square - last), ...varint(squares[square]!.length)]);
    last = square;
    for (final v in squares[square]!) {
      body.addAll([v & 255, v >> 8 & 255, v >> 16]);
    }
  }
  final count = ByteData(4)..setUint32(0, squares.length, Endian.little);
  final file = Uint8List.fromList([...'NAVIACC1'.codeUnits, ...count.buffer.asUint8List(), ...head, ...body]);
  return AccidentSpots(open: () async => ByteData.sublistView(file));
}
