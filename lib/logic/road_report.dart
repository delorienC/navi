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

  /// Where the driver ended the roadworks; null while they go on.
  final LatLng? end;

  const RoadReport({
    required this.id,
    required this.kind,
    required this.position,
    required this.madeAt,
    this.kmh,
    this.end,
  });

  /// Roadworks the driver is still in.
  bool get open => kind == ReportKind.roadworks && end == null;

  RoadReport copyWith({int? kmh, bool clearKmh = false, LatLng? end}) => RoadReport(
      id: id,
      kind: kind,
      position: position,
      madeAt: madeAt,
      kmh: clearKmh ? null : kmh ?? this.kmh,
      end: end ?? this.end);

  /// Closure and jam: the new route has to avoid them.
  bool get blocks => kind != ReportKind.roadworks;

  String encode() => jsonEncode({
        'id': id,
        'k': kind.index,
        'lat': position.latitude,
        'lon': position.longitude,
        'kmh': ?kmh,
        't': madeAt.millisecondsSinceEpoch,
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

  RoadReport add(ReportKind kind, LatLng position, {int? kmh}) {
    final now = _now();
    final report = RoadReport(
      id: '${now.microsecondsSinceEpoch}-${_counter++}',
      kind: kind,
      position: position,
      madeAt: now,
      kmh: kmh,
    );
    if (kind == ReportKind.roadworks) _list.removeWhere((r) => r.open); // one open at a time
    _list.add(report);
    _save();
    _onChange();
    return report;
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
