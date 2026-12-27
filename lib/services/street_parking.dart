import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'geo_math.dart';
import 'parking.dart';
import 'week_hours.dart';

/// The stretches of road beside which one may park, from a file in the app made
/// by tool/build_street_parking.py (format there). Only the squares asked for
/// are read.
class StreetParkingFile {
  static const asset = 'assets/roads/street_parking.bin';
  static const _magic = 'NAVISTP2';
  static Future<StreetParkingFile?>? _file;

  /// Read once from the app; null without the file. Tests set [override].
  static Uint8List? override;
  static Future<StreetParkingFile?> load() async {
    final given = override;
    return given == null ? await (_file ??= _read()) : StreetParkingFile(given);
  }

  static Future<StreetParkingFile?> _read() async {
    try {
      final data = await rootBundle.load(asset);
      return StreetParkingFile(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) { // an app without the file knows no street parking
      return null;
    }
  }

  final Uint8List _b;
  final ByteData _d;
  final _squares = <int, (int, int)>{};
  final _places = <int, List<Parking>>{};

  /// Throws if [_b] is not such a file.
  StreetParkingFile(this._b) : _d = ByteData.sublistView(_b) {
    if (String.fromCharCodes(_b.take(8)) != _magic) throw const FormatException('no street parking');
    final n = _d.getUint32(8, Endian.little), begin = 12 + n * 12;
    for (var i = 12; i < begin; i += 12) {
      _squares[_d.getUint32(i, Endian.little)] =
          (begin + _d.getUint32(i + 4, Endian.little), _d.getUint32(i + 8, Endian.little));
    }
  }

  List<Parking> _square(int lat, int lon) => _places[lat * 1000 + lon] ??= () {
        final where = _squares[lat * 1000 + lon];
        if (where == null) return const <Parking>[];
        var (i, n) = where;
        final names = [''];
        final many = _d.getUint16(i, Endian.little);
        i += 2;
        for (var k = 0; k < many; k++) {
          final length = _b[i++];
          names.add(utf8.decode(Uint8List.sublistView(_b, i, i + length), allowMalformed: true));
          i += length;
        }
        final weeks = [WeekHours.unknown];
        final spans = _d.getUint16(i, Endian.little);
        i += 2;
        for (var k = 0; k < spans; k++) {
          final parts = _b[i++];
          weeks.add(WeekHours([for (var m = 0; m < parts; m++) (_b[i + m * 3], _b[i + m * 3 + 1], _b[i + m * 3 + 2])]));
          i += parts * 3;
        }
        int next() => _d.getUint16((i += 2) - 2, Endian.little);
        final out = <Parking>[];
        for (; n > 0; n--) {
          final y = lat * 10000 + _d.getUint16(i, Endian.little), x = lon * 10000 + _d.getUint16(i + 2, Endian.little);
          final dy = _d.getInt16(i + 4, Endian.little), dx = _d.getInt16(i + 6, Endian.little);
          final flags = _b[i + 8], name = names[_d.getUint16(i + 9, Endian.little)];
          i += 11;
          final stay = flags & 4 == 0 ? null : _b[i++];
          final hours = flags & 16 == 0 ? null : weeks[next()];
          final zone = flags & 64 == 0 ? '' : names[next()];
          final paidAt = flags & 128 == 0 ? null : weeks[next()];
          out.add(Parking(ParkingKind.street, LatLng((y + dy / 2) / 1e5, (x + dx / 2) / 1e5),
              fee: ParkingFee.values[flags & 3],
              name: name,
              oneWay: flags & 8 != 0,
              rule: hours == null ? null : ParkingRule(permit: flags & 32 != 0, zone: zone, hours: hours),
              paidAt: paidAt,
              longest: stay == null ? null : Duration(minutes: stay * 15),
              stretch: (LatLng(y / 1e5, x / 1e5), LatLng((y + dy) / 1e5, (x + dx) / 1e5))));
        }
        return out;
      }();

  /// The stretches whose middle is at most [radius] metres from [at] with how
  /// far it is, the nearest first.
  List<(Parking, double)> near(LatLng at, double radius) {
    final lat = radius / 111000, lon = lat * 1.8; // enough up to 56 degrees north
    final out = <(Parking, double)>[];
    for (var y = ((at.latitude - lat) * 10).floor(); y <= ((at.latitude + lat) * 10).floor(); y++) {
      for (var x = ((at.longitude - lon) * 10).floor(); x <= ((at.longitude + lon) * 10).floor(); x++) {
        for (final p in _square(y, x)) {
          final d = distanceMeters(at, p.at);
          if (d <= radius) out.add((p, d));
        }
      }
    }
    return out..sort((a, b) => a.$2.compareTo(b.$2));
  }
}
