import 'dart:convert';
import 'dart:typed_data';

import 'package:navi/services/parking.dart';

/// A file as tool/build_parking.py writes it.
Uint8List parkingBytes(List<Parking> places) {
  void number(BytesBuilder to, int n, int bytes) => to.add([for (var i = 0; i < bytes; i++) n >> (8 * i) & 255]);
  final squares = <int, List<Parking>>{};
  for (final p in places) {
    final lat = (p.at.latitude * 1e5).round(), lon = (p.at.longitude * 1e5).round();
    (squares[lat ~/ 10000 * 1000 + lon ~/ 10000] ??= []).add(p);
  }
  final index = BytesBuilder()..add('NAVIPRK1'.codeUnits), data = BytesBuilder();
  number(index, squares.length, 4);
  for (final key in squares.keys.toList()..sort()) {
    number(index, key, 4);
    number(index, data.length, 4);
    number(index, squares[key]!.length, 4);
    for (final p in squares[key]!) {
      final hour = p.hourCents, day = p.dayCents, stay = p.longest, name = utf8.encode(p.name);
      number(data, (p.at.latitude * 1e5).round() % 10000, 2);
      number(data, (p.at.longitude * 1e5).round() % 10000, 2);
      number(data, p.kind.index | p.fee.index << 2 | (hour == null ? 0 : 16) | (day == null ? 0 : 32) |
          (stay == null ? 0 : 64) | (name.isEmpty ? 0 : 128), 1);
      if (hour != null) number(data, hour, 2);
      if (day != null) number(data, day, 2);
      if (stay != null) number(data, stay.inMinutes ~/ 15, 1);
      if (name.isNotEmpty) {
        number(data, name.length, 1);
        data.add(name);
      }
    }
  }
  return (index..add(data.toBytes())).toBytes();
}
