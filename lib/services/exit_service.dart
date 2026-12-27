import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../texts_errors.dart';
import 'geo_math.dart';
import 'overpass_service.dart';

/// A motorway junction (OSM `highway=motorway_junction`) with the ramp that
/// leaves the motorway there, if there is one.
class Junction {
  final LatLng at;
  final String? ref;
  final String? name;

  /// The exit ramp from the junction on, empty when only a ramp onto the
  /// motorway belongs to this junction.
  final List<LatLng> exitRamp;

  /// The ramp that joins the motorway here, ending at the junction; empty if
  /// there is none.
  final List<LatLng> entryRamp;

  const Junction({
    required this.at,
    this.ref,
    this.name,
    this.exitRamp = const [],
    this.entryRamp = const [],
  });

  bool get hasExit => exitRamp.length >= 2;
}

/// Finds motorway junctions and their exit ramps along a line from Overpass,
/// over the same servers as the speed limits.
class ExitService {
  static const searchRadius = 40;

  /// How close the start of a ramp must lie to its junction, in metres.
  static const _startTolerance = 8.0;

  final OverpassService _overpass;
  ExitService(this._overpass);

  /// Junctions within [searchRadius] m of [line]. Throws [OverpassException].
  Future<List<Junction>> junctionsAlong(List<LatLng> line) async {
    final body = await _overpass.post(buildQuery(line), check: _check);
    return parse(body);
  }

  static String buildQuery(List<LatLng> line) {
    final coords = line
        .map(
          (p) =>
              '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}',
        )
        .join(',');
    return '[out:json][timeout:25];'
        'node(around:$searchRadius,$coords)[highway=motorway_junction]->.j;'
        '(.j;way(bn.j)[highway=motorway_link];);'
        'out tags geom;';
  }

  static void _check(String body) {
    final json = _decode(body);
    final remark = json['remark'];
    if (remark is String && remark.contains('runtime error')) {
      throw OverpassException(ErrorTexts.overpassUnfinished);
    }
  }

  static Map<String, dynamic> _decode(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic> && json['elements'] is List) return json;
    } catch (_) {} // thrown below as unreadable
    throw OverpassException(ErrorTexts.overpassUnreadable);
  }

  /// Reads an Overpass answer into junctions (public for tests).
  static List<Junction> parse(String body) {
    final nodes = <Map<String, dynamic>>[];
    final ramps = <List<LatLng>>[];
    for (final e in _decode(body)['elements'] as List) {
      if (e is! Map<String, dynamic>) continue;
      try {
        if (e['type'] == 'node') {
          nodes.add(e);
        } else if (e['type'] == 'way') {
          final points = [
            for (final g in e['geometry'] as List)
              LatLng(
                (g['lat'] as num).toDouble(),
                (g['lon'] as num).toDouble(),
              ),
          ];
          final reversed = (e['tags'] as Map?)?['oneway'] == '-1';
          if (points.length >= 2) {
            ramps.add(reversed ? points.reversed.toList() : points);
          }
        }
      } catch (_) {} // one odd element does not spoil the rest
    }
    final out = <Junction>[];
    for (final n in nodes) {
      try {
        final at = LatLng(
          (n['lat'] as num).toDouble(),
          (n['lon'] as num).toDouble(),
        );
        final tags = (n['tags'] as Map?) ?? const {};
        final ref = (tags['ref'] as String?)?.trim(),
            name = (tags['name'] as String?)?.trim();
        final ramp = ramps
            .where((r) => distanceMeters(r.first, at) <= _startTolerance)
            .firstOrNull;
        out.add(
          Junction(
            at: at,
            ref: ref == null || ref.isEmpty ? null : ref,
            name: name == null || name.isEmpty ? null : name,
            exitRamp: ramp ?? const [],
            entryRamp: ramps
                    .where((r) => distanceMeters(r.last, at) <= _startTolerance)
                    .firstOrNull ??
                const [],
          ),
        );
      } catch (_) {} // one odd element does not spoil the rest
    }
    return out;
  }
}
