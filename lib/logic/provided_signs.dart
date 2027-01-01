import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/osm_points.dart';
import '../services/route_speed_limits.dart';
import '../services/speed_limit.dart';
import '../services/storage_service.dart';
import 'game/road_sign.dart';
import 'game/sign_kind.dart';
import 'own_limit.dart';
import 'way_ahead.dart';

/// Something OpenStreetMap knows on the way: a limit that begins ([kmh],
/// [liftSign] where it ends) or a sign ([kind]).
class ProvidedSign {
  final LatLng at;
  final int? kmh;
  final SignKind? kind;

  /// The direction of travel it is for, null for all or an unknown one.
  final double? bearing;

  const ProvidedSign.limit(this.at, int this.kmh) : kind = null, bearing = null;
  const ProvidedSign.sign(this.at, SignKind this.kind, {this.bearing}) : kmh = null;

  bool sameAs(ProvidedSign other) => kmh == other.kmh && kind == other.kind;
}

/// The limits, lights and crossings of OpenStreetMap on the next stretch of
/// the way, for the map. What the driver said counts more: it replaces them.
class ProvidedSigns {
  /// Shown this far ahead and behind the car (m).
  static const ahead = 600.0, behind = 80.0;

  /// Looks again after this way (m).
  static const every = 50.0;

  /// Most places ahead at once; the same thing this close is one place (m).
  static const maxPlaces = 5;
  static const onePlace = 40.0;

  /// A light this far from the way stands on another road (m).
  static const onWay = 8.0;

  /// A light up to this far (degrees) from the way is for it: its direction is a rough one.
  static const _turn = 70.0;

  /// An own limit or an own sign replaces the provided one this close (m).
  static const ownLimitNear = 150.0, ownSignNear = 50.0;

  static const _step = 25.0;

  final OsmPoints _points;

  ProvidedSigns([OsmPoints? points]) : _points = points ?? OsmPoints.instance;

  /// "Ampel gibt es nicht": the sign is hidden this near the place (m), looked
  /// for this far ahead and behind the car.
  static const absentNear = 50.0, absentReach = 200.0;

  /// Entries "kind|lat|lon", kept on the phone; null until read.
  List<String>? _absent;
  Future<void>? _reading;

  Future<void> _read() => _reading ??= () async {
    try {
      _absent = [...await StorageService().absentPoints()];
    } catch (_) {
      _absent = []; // unreadable: then the map shows all of them
    }
  }();

  bool _isAbsent(ProvidedSign s) => (_absent ?? const []).any((a) {
    final p = a.split('|');
    return p[0] == s.kind?.name && distanceMeters(LatLng(double.parse(p[1]), double.parse(p[2])), s.at) <= absentNear;
  });

  /// Hides the nearest sign of [kind] for good; returns how to show it again,
  /// null if there is none near.
  Future<void Function()?> hide(SignKind kind, WayAhead way, double along) async {
    if (!_found.any((s) => s.kind == kind)) return null;
    if (_absent == null) await _read();
    ProvidedSign? best;
    var nearest = absentReach;
    for (final s in _found) {
      if (s.kind != kind || _isAbsent(s)) continue;
      final m = _metres(way, along, s)?.abs();
      if (m != null && m <= nearest) (best, nearest) = (s, m);
    }
    if (best == null) return null;
    final entry = '${kind.name}|${best.at.latitude}|${best.at.longitude}';
    _absent!.add(entry);
    await StorageService().setAbsentPoints([..._absent!]);
    return () {
      _absent!.remove(entry);
      StorageService().setAbsentPoints([..._absent!]);
    };
  }

  List<ProvidedSign> _found = const [];
  Object? _wayKey;
  LatLng? _lookedAt;
  int _ways = -1;
  bool _hadPoints = false;

  void clear() {
    _found = const [];
    _wayKey = _lookedAt = null;
  }

  /// One fix at [me], [along] metres on [way]. [wayKey] is another object
  /// when the way leads elsewhere.
  void feed(WayAhead way, double along, LatLng me, Object wayKey, RouteSpeedLimits? limits) {
    _points.load();
    _read();
    final last = _lookedAt, ways = limits?.loadedWays ?? 0;
    if (last != null &&
        identical(wayKey, _wayKey) &&
        ways == _ways &&
        _points.ready == _hadPoints &&
        distanceMeters(last, me) < every) {
      return;
    }
    _wayKey = wayKey;
    _lookedAt = me;
    _ways = ways;
    _hadPoints = _points.ready;
    // Those just passed stay for a moment, the others are looked up again.
    final kept = [
      for (final s in _found)
        if (_metres(way, along, s) case final m? when m <= 0 && m >= -behind) s,
    ];
    for (final s in [if (limits != null) ..._limits(way, along, limits), ..._signs(way, along)]) {
      if (!kept.any((k) => k.sameAs(s) && distanceMeters(k.at, s.at) <= onePlace)) kept.add(s);
    }
    _found = kept;
  }

  static double? _metres(WayAhead way, double along, ProvidedSign s) {
    final m = way.along(s.at, s.bearing, turn: _turn);
    return m == null ? null : m - along;
  }

  /// Where the limit changes, found every [_step] metres; the next sample has
  /// to agree. The first known limit is the one driven now: no sign.
  List<ProvidedSign> _limits(WayAhead way, double along, RouteSpeedLimits limits) {
    int? at(double m) {
      if (m >= way.length) return null;
      final a = way.pointAt(m), b = way.pointAt(m + 15);
      if (distanceMeters(a, b) < 1) return null;
      final l = limits.limitAt(a, bearingDegrees(a, b));
      if (!l.showable) return null;
      return l.kind == SpeedLimitKind.none ? liftSign : l.kmh;
    }

    final out = <ProvidedSign>[];
    // Samples fixed along the way, so a place stays the same from look to look.
    final first = (along / _step).floor() * _step;
    int? now = at(first);
    for (var m = first + _step; m <= along + ahead + every; m += _step) {
      final v = at(m);
      if (v == null || v == now || at(m + _step) != v) continue;
      if (now != null) {
        var before = m - _step, begins = m;
        while (begins - before > 3) {
          final middle = (before + begins) / 2;
          at(middle) == v ? begins = middle : before = middle;
        }
        out.add(ProvidedSign.limit(way.pointAt(begins), v));
      }
      now = v;
    }
    return out;
  }

  List<ProvidedSign> _signs(WayAhead way, double along) {
    final line = [for (var m = along; m <= math.min(along + ahead + every, way.length); m += _step) way.pointAt(m)];
    if (line.isEmpty) return const [];
    final lats = [for (final p in line) p.latitude], lons = [for (final p in line) p.longitude];
    final found = <(double, ProvidedSign)>[];
    for (final p in _points.around(
      south: lats.reduce(math.min),
      west: lons.reduce(math.min),
      north: lats.reduce(math.max),
      east: lons.reduce(math.max),
    )) {
      final m = way.along(p.at, p.bearing, within: onWay, turn: _turn);
      if (m == null || m < along || m > along + ahead + every) continue;
      final kind = switch (p.kind) {
        OsmPointKind.light => SignKind.trafficLightHere,
        OsmPointKind.zebra => SignKind.zebra,
        OsmPointKind.railCrossing => SignKind.railCrossing,
      };
      found.add((m, ProvidedSign.sign(p.at, kind, bearing: p.bearing)));
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, s) in found) s];
  }

  /// What the map shows, the nearest first: at most [maxPlaces] places ahead
  /// and nothing the driver said here: [ownLimits] (with the town borders)
  /// and [ownSigns] on the way.
  List<ProvidedSign> shown(
    WayAhead way,
    double along, {
    required List<LatLng> ownLimits,
    required List<RoadSign> ownSigns,
  }) {
    final near = <(double, ProvidedSign)>[];
    for (final s in _found) {
      final m = _metres(way, along, s);
      if (m == null || m < -behind || m > ahead || _isAbsent(s)) continue;
      final said = s.kind == null
          ? ownLimits.any((o) => distanceMeters(o, s.at) <= ownLimitNear)
          : ownSigns.any((o) => o.kind == s.kind && distanceMeters(o.at, s.at) <= ownSignNear);
      if (!said) near.add((m, s));
    }
    near.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <ProvidedSign>[];
    var places = 0;
    double? place;
    for (final (m, s) in near) {
      if (m >= 0 && (place == null || m - place > onePlace)) {
        if (places == maxPlaces) break;
        places++;
        place = m;
      }
      out.add(s);
    }
    return out;
  }
}
