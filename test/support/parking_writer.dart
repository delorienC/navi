import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:navi/services/parking.dart';
import 'package:navi/services/week_hours.dart';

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
      number(
        data,
        p.kind.index |
            p.fee.index << 2 |
            (hour == null ? 0 : 16) |
            (day == null ? 0 : 32) |
            (stay == null ? 0 : 64) |
            (name.isEmpty ? 0 : 128),
        1,
      );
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
Parking street(
  String name,
  LatLng a,
  LatLng b, {
  ParkingFee fee = ParkingFee.unknown,
  bool oneWay = false,
  Duration? longest,
  ParkingRule? rule,
  WeekHours? paidAt,
}) => Parking(
  ParkingKind.street,
  LatLng((a.latitude + b.latitude) / 2, (a.longitude + b.longitude) / 2),
  name: name,
  fee: fee,
  oneWay: oneWay,
  longest: longest,
  stretch: (a, b),
  rule: rule,
  paidAt: paidAt,
);

/// A file as tool/build_street_parking.py writes it.
Uint8List streetParkingBytes(List<Parking> stretches) {
  void number(BytesBuilder to, int n, int bytes) => to.add([for (var i = 0; i < bytes; i++) n >> (8 * i) & 255]);
  int unit(double v) => (v * 1e5).round();
  final squares = <int, List<Parking>>{};
  for (final p in stretches) {
    final a = p.stretch!.$1;
    (squares[unit(a.latitude) ~/ 10000 * 1000 + unit(a.longitude) ~/ 10000] ??= []).add(p);
  }
  final index = BytesBuilder()..add('NAVISTP2'.codeUnits), data = BytesBuilder();
  number(index, squares.length, 4);
  for (final key in squares.keys.toList()..sort()) {
    number(index, key, 4);
    number(index, data.length, 4);
    number(index, squares[key]!.length, 4);
    final names = {
      for (final p in squares[key]!)
        for (final n in [p.name, p.rule?.zone ?? ''])
          if (n.isNotEmpty) n,
    }.toList()..sort();
    number(data, names.length, 2);
    for (final n in names) {
      final raw = utf8.encode(n);
      number(data, raw.length, 1);
      data.add(raw);
    }
    final weeks = {
      for (final p in squares[key]!)
        for (final w in [p.rule?.hours, p.paidAt])
          if (w != null && w.known) w,
    }.toList();
    number(data, weeks.length, 2);
    for (final w in weeks) {
      number(data, w.parts.length, 1);
      for (final (days, from, to) in w.parts) {
        data.add([days, from, to]);
      }
    }
    for (final p in squares[key]!) {
      final (a, b) = p.stretch!;
      final stay = p.longest, rule = p.rule, paidAt = p.paidAt;
      number(data, unit(a.latitude) % 10000, 2);
      number(data, unit(a.longitude) % 10000, 2);
      number(data, unit(b.latitude) - unit(a.latitude), 2);
      number(data, unit(b.longitude) - unit(a.longitude), 2);
      number(
        data,
        p.fee.index |
            (stay == null ? 0 : 4) |
            (p.oneWay ? 8 : 0) |
            (rule == null ? 0 : 16) |
            (rule?.permit ?? false ? 32 : 0) |
            (rule?.zone.isEmpty ?? true ? 0 : 64) |
            (paidAt == null ? 0 : 128),
        1,
      );
      number(data, names.indexOf(p.name) + 1, 2);
      if (stay != null) number(data, stay.inMinutes ~/ 15, 1);
      if (rule != null) number(data, weeks.indexOf(rule.hours) + 1, 2);
      if (rule != null && rule.zone.isNotEmpty) number(data, names.indexOf(rule.zone) + 1, 2);
      if (paidAt != null) number(data, weeks.indexOf(paidAt) + 1, 2);
    }
  }
  return (index..add(data.toBytes())).toBytes();
}
