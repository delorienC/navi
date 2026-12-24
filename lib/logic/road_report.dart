import 'dart:convert';

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/storage_service.dart';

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

  RoadReport copyWith({int? kmh, bool clearKmh = false, LatLng? end, bool? ahead, DateTime? madeAt}) => RoadReport(
      id: id,
      kind: kind,
      position: position,
      madeAt: madeAt ?? this.madeAt,
      kmh: clearKmh ? null : kmh ?? this.kmh,
      end: end ?? this.end,
      ahead: ahead ?? this.ahead,
      announced: announced,
      bearing: bearing);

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
        end: m['elat'] == null
            ? null
            : LatLng((m['elat'] as num).toDouble(), (m['elon'] as num).toDouble()),
      );
    } catch (_) {
      return null;
    }
  }
}

/// The reports of the driver. They are saved on the device. Closures and jams
/// are taken up again after a restart for [keepFor] and go when the navigation
/// ends; roadworks stay on the map until the driver lifts them (Dimitrios).
class RoadReports {
  /// A saved report older than this is not taken up again.
  static const keepFor = Duration(hours: 1);

  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  final void Function(String id)? _onRemoved;
  final _list = <RoadReport>[];
  int _counter = 0;

  RoadReports({StorageService? storage, DateTime Function()? now, void Function()? onChange,
      void Function(String id)? onRemoved})
      : _onRemoved = onRemoved, // ignore: prefer_initializing_formals
        _storage = storage ?? StorageService(),
        _now = now ?? DateTime.now,
        _onChange = onChange ?? (() {});

  List<RoadReport> get all => List.unmodifiable(_list);

  /// The reports the route has to avoid.
  List<LatLng> get blockedPoints => [for (final r in _list) if (r.blocks) r.position];

  RoadReport? ofKind(ReportKind kind) {
    for (final r in _list.reversed) {
      if (r.kind == kind) return r;
    }
    return null;
  }

  bool has(ReportKind kind) => ofKind(kind) != null;

  /// Takes up the saved roadworks and the closures and jams that are still
  /// young enough.
  Future<void> load() async {
    final saved = await _storage.roadReports();
    final fresh = [
      for (final r in saved)
        if (r.kind == ReportKind.roadworks || _now().difference(r.madeAt) <= keepFor) r
    ];
    if (fresh.isEmpty) return;
    _list
      ..clear()
      ..addAll(fresh);
    _onChange();
  }

  /// The roadworks the driver is in, null if none.
  RoadReport? get openRoadworks {
    for (final r in _list.reversed) {
      if (r.open) return r;
    }
    return null;
  }

  /// A new limit within the open roadworks.
  void setRoadworksLimit(int? kmh) => _replaceOpen((r) => r.copyWith(kmh: kmh, clearKmh: kmh == null));

  /// The driver ends the roadworks at [at]: drawn from start to end until lifted.
  bool endRoadworks(LatLng at) => _replaceOpen((r) => r.copyWith(end: at));

  bool _replaceOpen(RoadReport Function(RoadReport) change) {
    final r = openRoadworks;
    if (r == null) return false;
    _list[_list.indexOf(r)] = change(r);
    _save();
    _onChange();
    return true;
  }

  RoadReport add(ReportKind kind, LatLng position, {int? kmh, bool ahead = false, bool announced = false, double? bearing}) {
    final now = _now();
    final report = RoadReport(
      id: '${now.microsecondsSinceEpoch}-${_counter++}',
      kind: kind,
      position: position,
      madeAt: now,
      kmh: kmh,
      ahead: ahead,
      announced: ahead || announced,
      bearing: bearing,
    );
    if (kind == ReportKind.roadworks && !ahead) _list.removeWhere((r) => r.open); // one open at a time
    _list.add(report);
    _save();
    _onChange();
    return report;
  }

  /// The roadworks saved at [at] in this direction, null if there are none.
  RoadReport? knownWorks(LatLng at, double? heading, double within) {
    for (final r in _list.reversed) {
      if (r.kind != ReportKind.roadworks || distanceMeters(r.position, at) > within) continue;
      if (heading == null || r.bearing == null || angleBetween(heading, r.bearing!) <= 60) return r;
    }
    return null;
  }

  /// The driver is in the known roadworks [r] again: they go on.
  void reopen(RoadReport r, int? kmh) {
    final i = _list.indexOf(r);
    if (i < 0) return;
    _list[i] = RoadReport(id: r.id, kind: r.kind, position: r.position, madeAt: _now(), kmh: kmh, announced: r.announced, bearing: r.bearing);
    _save();
    _onChange();
  }

  /// The driver sees the known roadworks [r] ahead: their mark stays, and the
  /// car is in them from there on.
  RoadReport expect(RoadReport r, int? kmh) {
    final again = RoadReport(
        id: r.id, kind: r.kind, position: r.position, madeAt: _now(), kmh: kmh ?? r.kmh, ahead: true, announced: r.announced, bearing: r.bearing);
    _list[_list.indexOf(r)] = again;
    _save();
    _onChange();
    return again;
  }

  /// Puts [r] back as it was ("zurück" after [reopen]).
  void revert(RoadReport r) {
    final i = _list.indexWhere((x) => x.id == r.id);
    if (i < 0) return;
    _list[i] = r;
    _save();
    _onChange();
  }

  /// Roadworks nobody confirmed for this long are asked about.
  static const askAfter = Duration(days: 28);

  bool isStale(RoadReport r) =>
      r.kind == ReportKind.roadworks && !r.open && !r.ahead && _now().difference(r.madeAt) >= askAfter;

  /// How long ago [r] was last seen by the driver.
  Duration unconfirmed(RoadReport r) => _now().difference(r.madeAt);

  /// "Noch da" on the check page: good for another [askAfter].
  void confirm(String id) {
    final i = _list.indexWhere((r) => r.id == id);
    if (i < 0) return;
    _list[i] = _list[i].copyWith(madeAt: _now());
    _save();
    _onChange();
  }

  /// The mark [id] stands elsewhere (check page).
  void move(String id, LatLng to) {
    final i = _list.indexWhere((r) => r.id == id);
    if (i < 0) return;
    final r = _list[i];
    _list[i] = RoadReport(
        id: r.id, kind: r.kind, position: to, madeAt: r.madeAt, kmh: r.kmh, end: r.end, ahead: r.ahead, announced: r.announced, bearing: r.bearing);
    _save();
    _onChange();
  }

  /// The car has reached the announced roadworks [id]: they are open now.
  bool reach(String id) {
    final i = _list.indexWhere((r) => r.id == id && r.ahead);
    if (i < 0) return false;
    final r = _list[i].copyWith(ahead: false), b = r.bearing;
    // Saved here before: confirmed, no second mark.
    for (final old in _list) {
      if (old.id == id || b == null || old.bearing == null || old.kind != r.kind) continue;
      if (distanceMeters(old.position, r.position) > 60 || angleBetween(b, old.bearing!) > 60) continue;
      _list.removeAt(i);
      _list.removeWhere((x) => x.open && x.id != old.id);
      reopen(old, r.kmh);
      return true;
    }
    _list.removeWhere((x) => x.open); // one open at a time
    _list[_list.indexWhere((x) => x.id == id)] = r;
    _save();
    _onChange();
    return true;
  }

  /// The roadworks the driver means by "Baustelle weg": the nearest one at the
  /// car, a little ahead (up to [lookAhead] m, in the driving direction) or
  /// behind ([lookBehind] m), also anywhere along stretches that go on or
  /// were ended here. Null if there is none.
  RoadReport? nearestWorks(LatLng pos, double? heading,
      {double lookAhead = 400, double lookBehind = 150, double side = 100, Duration? freshFor}) {
    RoadReport? best;
    var bestScore = double.infinity;
    for (final r in _list) {
      if (r.kind != ReportKind.roadworks) continue;
      if (freshFor != null && _now().difference(r.madeAt) <= freshFor) continue; // said just now
      var score = double.infinity;
      final end = r.end;
      if (r.open) {
        final d = distanceMeters(pos, r.position);
        if (d <= 3000) score = 0; // the car is in them
      } else if (end != null) {
        final line = [r.position, end];
        if (projectOnLine(pos, line, cumulativeDistances(line)).offset <= side) score = 0;
      }
      for (final p in [r.position, ?end]) {
        final d = distanceMeters(pos, p);
        if (heading == null) {
          if (d <= lookAhead) score = score < d ? score : d;
          continue;
        }
        final gap = angleBetween(heading, bearingDegrees(pos, p)) * math.pi / 180;
        final forward = d * math.cos(gap), across = d * math.sin(gap);
        if (forward >= -lookBehind && forward <= lookAhead && across.abs() <= side) {
          score = score < d ? score : d;
        }
      }
      if (score < bestScore) {
        best = r;
        bestScore = score;
      }
    }
    return best;
  }

  /// Puts a lifted report back ("zurück"); false if it is there already.
  bool restore(RoadReport r) {
    if (_list.any((x) => x.id == r.id)) return false;
    _list.add(r);
    _save();
    _onChange();
    return true;
  }

  /// Lifts one report. Returns true if it existed.
  bool remove(String id) {
    final before = _list.length;
    _list.removeWhere((r) => r.id == id);
    if (_list.length == before) return false;
    _onRemoved?.call(id);
    _save();
    _onChange();
    return true;
  }

  /// Lifts the last report of [kind].
  bool removeKind(ReportKind kind) {
    final r = ofKind(kind);
    return r != null && remove(r.id);
  }

  /// Removes the closures and jams that lie behind the car: [behind] says if
  /// a point has been passed.
  void dropPassed(bool Function(LatLng point) behind) {
    final gone = [for (final r in _list) if (r.blocks && behind(r.position)) r.id];
    if (gone.isEmpty) return;
    _list.removeWhere((r) => gone.contains(r.id));
    _save();
    _onChange();
  }

  /// The navigation ends: closures and jams go, roadworks stay until lifted;
  /// open ones end where the navigation ended.
  void clear({LatLng? at}) {
    if (_list.isEmpty) return;
    _list.removeWhere((r) => r.blocks);
    for (var i = 0; i < _list.length; i++) {
      if (_list[i].open) _list[i] = _list[i].copyWith(end: at ?? _list[i].position);
    }
    _save();
    _onChange();
  }

  /// One save after the other, so an older list never replaces a newer one.
  Future<void> _saving = Future.value();

  void _save() {
    final encoded = [for (final r in _list) r.encode()];
    _saving = _saving.then((_) => _storage.setRoadReports(encoded));
  }
}
