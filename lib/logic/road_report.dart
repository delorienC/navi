import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// What the driver reports on the road.
enum ReportKind { roadworks, closure, jam }

/// A report the driver made: drawn on the map until it is lifted.
class RoadReport {
  final String id;
  final ReportKind kind;
  final LatLng position;

  /// The limit the driver set for the roadworks, null for closure and jam.
  final int? kmh;
  final DateTime madeAt;

  /// Where the driver ended the roadworks; null while they go on.
  final LatLng? end;

  /// Roadworks the driver announced ("Baustelle 2 Kilometer voraus") that the
  /// car has not reached yet: no limit, not open, until the car is there.
  final bool ahead;

  /// The spot was announced, not seen: the driver gave it from afar. It stays
  /// so after the car has reached it, and never goes to OpenStreetMap.
  final bool announced;

  /// The direction of travel when it was made, null if unknown.
  final double? bearing;

  const RoadReport({
    required this.id,
    required this.kind,
    required this.position,
    required this.madeAt,
    this.kmh,
    this.end,
    this.ahead = false,
    this.announced = false,
    this.bearing,
  });

  /// Roadworks the driver is still in.
  bool get open => kind == ReportKind.roadworks && end == null && !ahead;

  /// Made on the opposite carriageway for a car driving to [heading]. Without a
  /// saved direction, start and end tell it; false if nothing does.
  bool isOtherSide(double? heading) {
    final to = end;
    final along = bearing ?? (to != null && distanceMeters(position, to) >= 20 ? bearingDegrees(position, to) : null);
    return heading != null && along != null && angleBetween(heading, along) > 120;
  }

  RoadReport copyWith({int? kmh, bool clearKmh = false, LatLng? end, bool? ahead, DateTime? madeAt}) => RoadReport(
    id: id,
    kind: kind,
    position: position,
    madeAt: madeAt ?? this.madeAt,
    kmh: clearKmh ? null : kmh ?? this.kmh,
    end: end ?? this.end,
    ahead: ahead ?? this.ahead,
    announced: announced,
    bearing: bearing,
  );

  /// Closure and jam: the new route has to avoid them.
  bool get blocks => kind != ReportKind.roadworks;

  String encode() => jsonEncode({
    'id': id,
    'k': kind.index,
    'lat': position.latitude,
    'lon': position.longitude,
    'kmh': ?kmh,
    't': madeAt.millisecondsSinceEpoch,
    if (ahead) 'ah': true,
    if (announced) 'an': true,
    'b': ?bearing,
    if (end != null) 'elat': end!.latitude,
    if (end != null) 'elon': end!.longitude,
  });

  static RoadReport? decode(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final k = m['k'] as int;
      if (k < 0 || k >= ReportKind.values.length) return null;
      return RoadReport(
        id: m['id'] as String,
        kind: ReportKind.values[k],
        position: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
        kmh: m['kmh'] as int?,
        madeAt: DateTime.fromMillisecondsSinceEpoch(m['t'] as int),
        ahead: m['ah'] == true,
        announced: m['an'] == true,
        bearing: (m['b'] as num?)?.toDouble(),
        end: m['elat'] == null ? null : LatLng((m['elat'] as num).toDouble(), (m['elon'] as num).toDouble()),
      );
    } catch (_) {
      return null;
    }
  }
}
