import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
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

/// A stretch beside which one may park, from [a] to [b].
Parking street(String name, LatLng a, LatLng b, {ParkingFee fee = ParkingFee.unknown, bool oneWay = false, Duration? longest}) =>
    Parking(ParkingKind.street, LatLng((a.latitude + b.latitude) / 2, (a.longitude + b.longitude) / 2),
        name: name, fee: fee, oneWay: oneWay, longest: longest, stretch: (a, b));

/// A file as tool/build_street_parking.py writes it.
Uint8List streetParkingBytes(List<Parking> stretches) {
  void number(BytesBuilder to, int n, int bytes) => to.add([for (var i = 0; i < bytes; i++) n >> (8 * i) & 255]);
  int unit(double v) => (v * 1e5).round();
  final squares = <int, List<Parking>>{};
  for (final p in stretches) {
    final a = p.stretch!.$1;
    (squares[unit(a.latitude) ~/ 10000 * 1000 + unit(a.longitude) ~/ 10000] ??= []).add(p);
  }
  final index = BytesBuilder()..add('NAVISTP1'.codeUnits), data = BytesBuilder();
  number(index, squares.length, 4);
  for (final key in squares.keys.toList()..sort()) {
    number(index, key, 4);
    number(index, data.length, 4);
    number(index, squares[key]!.length, 4);
    final names = {for (final p in squares[key]!) if (p.name.isNotEmpty) p.name}.toList()..sort();
    number(data, names.length, 2);
    for (final n in names) {
      final raw = utf8.encode(n);
      number(data, raw.length, 1);
      data.add(raw);
    }
    for (final p in squares[key]!) {
      final (a, b) = p.stretch!;
      final stay = p.longest;
      number(data, unit(a.latitude) % 10000, 2);
      number(data, unit(a.longitude) % 10000, 2);
      number(data, unit(b.latitude) - unit(a.latitude), 2);
      number(data, unit(b.longitude) - unit(a.longitude), 2);
      number(data, p.fee.index | (stay == null ? 0 : 4) | (p.oneWay ? 8 : 0), 1);
      number(data, names.indexOf(p.name) + 1, 2);
      if (stay != null) number(data, stay.inMinutes ~/ 15, 1);
    }
  }
  return (index..add(data.toBytes())).toBytes();
}
