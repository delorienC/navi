import 'dart:convert';

import 'package:latlong2/latlong.dart';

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

  const RoadReport({
    required this.id,
    required this.kind,
    required this.position,
    required this.madeAt,
    this.kmh,
  });

  /// Closure and jam: the new route has to avoid them.
  bool get blocks => kind != ReportKind.roadworks;

  String encode() => jsonEncode({
        'id': id,
        'k': kind.index,
        'lat': position.latitude,
        'lon': position.longitude,
        'kmh': ?kmh,
        't': madeAt.millisecondsSinceEpoch,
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
      );
    } catch (_) {
      return null;
    }
  }
}

/// The reports of the driver during a navigation. They are saved on the device,
/// so they are drawn again after a restart, but not longer than [keepFor].
/// Roadworks belong to the own speed limit: when it goes (lifted, tapped off
/// or fallen back after blinking) the roadworks go with it.
class RoadReports {
  /// A saved report older than this is not taken up again.
  static const keepFor = Duration(hours: 1);

  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  final _list = <RoadReport>[];
  bool _limitSeen = false;
  int _counter = 0;

  RoadReports({StorageService? storage, DateTime Function()? now, void Function()? onChange})
      : _storage = storage ?? StorageService(),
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

  /// Takes up the saved reports that are still young enough.
  Future<void> load() async {
    final saved = await _storage.roadReports();
    // Roadworks only make sense with the own limit that belongs to them.
    final ownLimit = await _storage.ownLimit();
    final fresh = [
      for (final r in saved)
        if (_now().difference(r.madeAt) <= keepFor &&
            (r.kind != ReportKind.roadworks || ownLimit != null))
          r
    ];
    if (fresh.isEmpty) return;
    _list
      ..clear()
      ..addAll(fresh);
    _onChange();
  }

  RoadReport add(ReportKind kind, LatLng position, {int? kmh}) {
    final now = _now();
    final report = RoadReport(
      id: '${now.microsecondsSinceEpoch}-${_counter++}',
      kind: kind,
      position: position,
      madeAt: now,
      kmh: kmh,
    );
    if (kind == ReportKind.roadworks) _list.removeWhere((r) => r.kind == kind); // one at a time
    _list.add(report);
    if (kind == ReportKind.roadworks) _limitSeen = true;
    _save();
    _onChange();
    return report;
  }

  /// Lifts one report. Returns true if it existed.
  bool remove(String id) {
    final before = _list.length;
    _list.removeWhere((r) => r.id == id);
    if (_list.length == before) return false;
    _save();
    _onChange();
    return true;
  }

  /// Lifts the last report of [kind].
  bool removeKind(ReportKind kind) {
    final r = ofKind(kind);
    return r != null && remove(r.id);
  }

  /// Call with every change of the own limit. Once it has been on and is off
  /// again, the roadworks are lifted. Returns true if they were.
  bool syncLimit({required bool ownActive}) {
    if (ownActive) {
      _limitSeen = true;
      return false;
    }
    if (!_limitSeen) return false;
    _limitSeen = false;
    final had = has(ReportKind.roadworks);
    if (had) removeKind(ReportKind.roadworks);
    return had;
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

  /// The navigation ends: all reports go.
  void clear() {
    _limitSeen = false;
    if (_list.isEmpty) return;
    _list.clear();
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
