import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../logic/time_window.dart';
import 'geo_math.dart';
import 'road_class.dart';

/// One stretch on which the driver had set an own speed limit: the value, the
/// road class, where and when it was set and where and when it ended. A
/// position is null if no fix was known at that moment.
class OwnTrail {
  /// The tapped sign (0 is lifting) and the limit in km/h (-1 is no limit).
  final int sign;
  final int kmh;
  final RoadClass roadClass;
  final LatLng? from;
  final LatLng? to;
  final DateTime startedAt;
  final DateTime endedAt;

  /// The way driven while the limit held, thinned out; empty for stretches
  /// saved before the way was recorded.
  final List<LatLng> path;

  /// The hours in which the limit holds; null: always (also for stretches
  /// saved before there were hours).
  final TimeWindow? window;

  /// How far the limit holds from [from] on ("für 2 Kilometer"); null: as far
  /// as it was driven.
  final int? length;

  /// Set for an exit ("Tempo 60 rechts"): it does not hold on the road beside.
  final bool exit;

  /// True if a turn or leaving the route ended it, false if anything else did
  /// (the drive was over); null for stretches saved before this was noted.
  final bool? turned;

  const OwnTrail({
    required this.sign,
    required this.kmh,
    required this.roadClass,
    required this.from,
    required this.to,
    required this.startedAt,
    required this.endedAt,
    this.path = const [],
    this.window,
    this.length,
    this.exit = false,
    this.turned,
  });

  /// The same stretch with another start, end or way; a length belongs to the
  /// whole stretch and is dropped.
  OwnTrail copyWith({LatLng? from, LatLng? to, List<LatLng>? path}) => OwnTrail(
    sign: sign,
    kmh: kmh,
    roadClass: roadClass,
    from: from ?? this.from,
    to: to ?? this.to,
    startedAt: startedAt,
    endedAt: endedAt,
    path: path ?? this.path,
    window: window,
    exit: exit,
    turned: to == null || to == this.to ? turned : false,
  );

  /// The same stretch with what stands below its sign.
  OwnTrail withPlate({TimeWindow? window, int? length}) => OwnTrail(
    sign: sign,
    kmh: kmh,
    roadClass: roadClass,
    from: from,
    to: to,
    startedAt: startedAt,
    endedAt: endedAt,
    path: path,
    window: window,
    length: length,
    exit: exit,
    turned: turned,
  );

  /// A 50 on a motorway that nobody drove as one, or that was over at once:
  /// the 50 of a town that once went on there, not a limit the driver gave.
  bool get isTownLeftover {
    if (kmh != 50 || roadClass != RoadClass.motorway) return false;
    final way = path.length >= 2 ? path : [?from, ?to];
    var metres = 0.0;
    for (var i = 1; i < way.length; i++) {
      metres += distanceMeters(way[i - 1], way[i]);
    }
    final hours = endedAt.difference(startedAt).inMilliseconds / 3600000;
    return metres < 100 || metres / 1000 > 65 * hours;
  }

  String encode() => jsonEncode({
    'sign': sign,
    'kmh': kmh,
    'road': roadClass.name,
    'from': _point(from),
    'to': _point(to),
    'start': startedAt.millisecondsSinceEpoch,
    'end': endedAt.millisecondsSinceEpoch,
    if (path.isNotEmpty) 'path': [for (final p in path) _point(p)],
    if (window != null) 'win': window!.toJson(),
    'len': ?length,
    if (exit) 'exit': true,
    'turned': ?turned,
  });

  /// Reads a saved stretch; null if it is broken.
  static OwnTrail? decode(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return OwnTrail(
        sign: j['sign'] as int,
        kmh: j['kmh'] as int,
        roadClass: RoadClass.values.byName(j['road'] as String),
        from: _read(j['from']),
        to: _read(j['to']),
        startedAt: DateTime.fromMillisecondsSinceEpoch(j['start'] as int),
        endedAt: DateTime.fromMillisecondsSinceEpoch(j['end'] as int),
        path: [for (final p in (j['path'] as List? ?? const [])) ?_read(p)],
        window: TimeWindow.fromJson(j['win']),
        length: j['len'] as int?,
        exit: j['exit'] == true,
        turned: j['turned'] as bool?,
      );
    } catch (_) {
      // a broken saved entry is left out
      return null;
    }
  }

  static List<double>? _point(LatLng? p) => p == null ? null : [p.latitude, p.longitude];

  static LatLng? _read(Object? v) => v is List ? LatLng((v[0] as num).toDouble(), (v[1] as num).toDouble()) : null;
}

/// A new path point is kept only this far (m) from the last one.
const pathStep = 20.0;

/// No more points than this are kept for one stretch.
const maxPathPoints = 1000;

/// Adds [p] to [path] if it is far enough from the last point and there is
/// room. Returns true if it was added.
bool addPathPoint(List<LatLng> path, LatLng p) {
  if (path.length >= maxPathPoints) return false;
  if (path.isNotEmpty && distanceMeters(path.last, p) < pathStep) return false;
  path.add(p);
  return true;
}

/// Two stretches count as the same if both ends are within 30 m.
bool sameStretch(OwnTrail a, OwnTrail b) {
  bool near(LatLng? p, LatLng? q) => p != null && q != null && distanceMeters(p, q) <= 30;
  return near(a.from, b.from) && near(a.to, b.to);
}
