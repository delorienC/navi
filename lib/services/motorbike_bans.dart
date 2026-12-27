import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';

/// The roads open to cars but closed to motorbikes, from a file in the app
/// made by tool/build_motorbike.py (format there).
class MotorbikeBans {
  static const asset = 'assets/roads/motorbike.bin';
  static const _magic = 'NAVIBIK1';
  static Future<MotorbikeBans?>? _file;

  /// Read once from the app; null without the file. Tests set [override].
  static MotorbikeBans? override;
  static Future<MotorbikeBans?> load() async => override ?? await (_file ??= _read());

  static Future<MotorbikeBans?> _read() async {
    try {
      final data = await rootBundle.load(asset);
      return MotorbikeBans(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) {
      // an app without the file knows no bans
      return null;
    }
  }

  final _roads = <({bool weekend, List<LatLng> line})>[];

  /// Throws if [file] is not such a file.
  MotorbikeBans(Uint8List file) {
    if (String.fromCharCodes(file.take(8)) != _magic) throw const FormatException('no motorbike roads');
    final d = ByteData.sublistView(file);
    var i = 12;
    for (var n = d.getUint32(8, Endian.little); n > 0; n--) {
      final weekend = file[i] == 1, points = d.getUint16(i + 1, Endian.little);
      var lat = d.getInt32(i + 3, Endian.little), lon = d.getInt32(i + 7, Endian.little);
      i += 11;
      final line = [LatLng(lat / 1e5, lon / 1e5)];
      for (var k = 1; k < points; k++, i += 4) {
        lat += d.getInt16(i, Endian.little);
        lon += d.getInt16(i + 2, Endian.little);
        line.add(LatLng(lat / 1e5, lon / 1e5));
      }
      _roads.add((weekend: weekend, line: line));
    }
  }

  /// Those between and around [a] and [b] that are closed on the day of [now],
  /// in both directions.
  List<List<LatLng>> around(LatLng a, LatLng b, DateTime now) {
    final room = 0.1 + distanceMeters(a, b) / 111195 * 0.4;
    final south = math.min(a.latitude, b.latitude) - room, north = math.max(a.latitude, b.latitude) + room;
    final west = math.min(a.longitude, b.longitude) - room * 1.5,
        east = math.max(a.longitude, b.longitude) + room * 1.5;
    final free = now.weekday < DateTime.saturday;
    return [
      for (final r in _roads)
        if (!(r.weekend && free) &&
            r.line.first.latitude >= south &&
            r.line.first.latitude <= north &&
            r.line.first.longitude >= west &&
            r.line.first.longitude <= east) ...[
          r.line,
          r.line.reversed.toList(),
        ],
    ];
  }

  /// Whether [route] runs along one of [closed], not only over it.
  static bool onto(RouteResult route, List<List<LatLng>> closed) {
    int cell(LatLng p) => (p.latitude * 1000).floor() * 1000000 + (p.longitude * 1000).floor();
    final passed = <int>{};
    for (var i = 0; i + 1 < route.points.length; i++) {
      final a = route.points[i], b = route.points[i + 1];
      final parts = (distanceMeters(a, b) / 40).ceil() + 1;
      for (var k = 0; k <= parts; k++) {
        passed.add(
          cell(
            LatLng(
              a.latitude + (b.latitude - a.latitude) * k / parts,
              a.longitude + (b.longitude - a.longitude) * k / parts,
            ),
          ),
        );
      }
    }
    for (final line in closed) {
      final far = cumulativeDistances(line);
      if (far.last < 20) continue;
      final enough = math.min(4, far.last ~/ 15 + 1); // 45 m, or all of a short one
      var on = 0;
      for (var m = 0.0; m <= far.last; m += 15) {
        final p = pointAlong(line, far, m);
        final near = passed.contains(cell(p)) && projectOnLine(p, route.points, route.cumulative).offset <= 10;
        on = near ? on + 1 : 0;
        if (on >= enough) return true;
      }
    }
    return false;
  }
}
