import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'geo_math.dart';
import 'week_hours.dart';

/// The first four in the order of the file (tool/build_parking.py); [street] is
/// beside the road (see StreetParkingFile).
enum ParkingKind { open, multiStorey, underground, motorbike, street }

/// What the map says about money; [unknown] is never shown as free.
enum ParkingFee { unknown, free, paid }

/// A public car park, a place for motorbikes, or a stretch of road beside which
/// one may park.
class Parking {
  final ParkingKind kind;
  final ParkingFee fee;
  final LatLng at;
  final String name;

  /// The road beside which one parks, from its start to its end; may it be
  /// driven that way only. [at] is its middle, [name] that of the street.
  final (LatLng, LatLng)? stretch;
  final bool oneWay;

  /// Prices in cents and the longest stay, where the map knows them.
  final int? hourCents, dayCents;
  final Duration? longest;

  /// Who may not park there and when; the hours that cost something.
  final ParkingRule? rule;
  final WeekHours? paidAt;
  const Parking(this.kind, this.at,
      {this.fee = ParkingFee.unknown, this.name = '', this.hourCents, this.dayCents, this.longest, this.stretch, this.oneWay = false, this.rule, this.paidAt});
}

/// The car parks of the whole country, from a file in the app made by
/// tool/build_parking.py (format there). Only the squares asked for are read.
class ParkingFile {
  static const asset = 'assets/roads/parking.bin';
  static const _magic = 'NAVIPRK1';
  static Future<Uint8List?>? _file;

  /// Read once from the app; null without the file. Tests set [override].
  static Uint8List? override;
  static Future<Uint8List?> bytes() async => override ?? await (_file ??= _read());

  static Future<Uint8List?> _read() async {
    try {
      final data = await rootBundle.load(asset);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) { // an app without the file knows no parking places
      return null;
    }
  }

  final Uint8List _b;
  final ByteData _d;
  final _squares = <int, (int, int)>{};
  final _places = <int, List<Parking>>{};

  /// Throws if [_b] is not such a file.
  ParkingFile(this._b) : _d = ByteData.sublistView(_b) {
    if (String.fromCharCodes(_b.take(8)) != _magic) throw const FormatException('no parking');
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
        final out = <Parking>[];
        for (; n > 0; n--) {
          final at = LatLng((lat * 10000 + _d.getUint16(i, Endian.little)) / 1e5,
              (lon * 10000 + _d.getUint16(i + 2, Endian.little)) / 1e5);
          final flags = _b[i + 4];
          i += 5;
          int? hour, day, stay;
          var name = '';
          if (flags & 16 != 0) {
            hour = _d.getUint16(i, Endian.little);
            i += 2;
          }
          if (flags & 32 != 0) {
            day = _d.getUint16(i, Endian.little);
            i += 2;
          }
          if (flags & 64 != 0) stay = _b[i++];
          if (flags & 128 != 0) {
            final length = _b[i++];
            name = utf8.decode(Uint8List.sublistView(_b, i, i + length), allowMalformed: true);
            i += length;
          }
          out.add(Parking(ParkingKind.values[flags & 3], at,
              fee: ParkingFee.values[flags >> 2 & 3],
              name: name,
              hourCents: hour,
              dayCents: day,
              longest: stay == null ? null : Duration(minutes: stay * 15)));
        }
        return out;
      }();

  /// The places at most [radius] metres from [at] with how far they are, the
  /// nearest first.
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
