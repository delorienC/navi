import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/storage_service.dart';
import 'road_report.dart';
import 'works_stretch.dart';

part 'road_reports_kept.dart';

/// The reports of the driver. They are saved on the device. Closures and jams
/// are taken up again after a restart for [keepFor] and go when the navigation
/// ends; roadworks stay on the map until the driver lifts them.
class RoadReports {
  /// A saved report older than this is not taken up again.
  static const keepFor = Duration(hours: 1);

  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  final void Function(String id)? _onRemoved;
  final _list = <RoadReport>[];
  int _counter = 0;

  RoadReports({
    StorageService? storage,
    DateTime Function()? now,
    void Function()? onChange,
    void Function(String id)? onRemoved,
  }) : _onRemoved = onRemoved, // ignore: prefer_initializing_formals
       _storage = storage ?? StorageService(),
       _now = now ?? DateTime.now,
       _onChange = onChange ?? (() {});

  List<RoadReport> get all => List.unmodifiable(_list);

  /// The reports the route has to avoid.
  List<LatLng> get blockedPoints => [
    for (final r in _list)
      if (r.blocks) r.position,
  ];

  RoadReport? ofKind(ReportKind kind) {
    for (final r in _list.reversed) {
      if (r.kind == kind) return r;
    }
    return null;
  }

  bool has(ReportKind kind) => ofKind(kind) != null;

  /// Entries this version cannot read; they are written back as they were.
  var _unreadable = const <String>[];

  /// Reports from earlier runs of the app: a new one never deletes them.
  final _restored = <String>{};

  /// Reports lifted before the saved ones were read: they must not come back.
  final _lifted = <String>{};
  Future<bool>? _reading;

  /// Takes up the saved roadworks and the closures and jams that are still
  /// young enough, beside what was reported meanwhile. Roadworks left open end
  /// where they began: the car may be anywhere by now, and "Baustelle Ende"
  /// there must not draw them across the country. Read once; if that
  /// fails, the next call tries again.
  Future<void> load() async {
    if (!await (_reading ??= _read())) return;
    final before = _list.length;
    _list.removeWhere(_outdated);
    if (_list.length != before) _onChange();
  }

  bool _outdated(RoadReport r) => r.blocks && _now().difference(r.madeAt) > keepFor;

  Future<bool> _read() async {
    final List<String> raw;
    try {
      raw = await _storage.roadReportsRaw();
    } catch (_) {
      _reading = null; // nothing is known of the saved ones: try again later
      return false;
    }
    final saved = {for (final r in raw) r: RoadReport.decode(r)};
    _unreadable = [
      for (final e in saved.entries)
        if (e.value == null) e.key,
    ];
    final known = {for (final r in _list) r.id, ..._lifted};
    final fresh = [
      for (final r in saved.values)
        if (r != null && !known.contains(r.id) && !_outdated(r)) r.open ? r.left() : r,
    ];
    if (fresh.isEmpty) return true;
    _restored.addAll(fresh.map((r) => r.id));
    _list.insertAll(0, fresh);
    _onChange();
    return true;
  }

  /// One open at a time: the others go. Those of an earlier run end instead,
  /// they are no slip of the tongue just now.
  void _closeOpen({String? except}) {
    for (final r in [..._list]) {
      if (!r.open || r.id == except) continue;
      if (_restored.contains(r.id)) {
        _list[_list.indexOf(r)] = r.left();
      } else {
        _list.remove(r);
        _lifted.add(r.id);
      }
    }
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

  /// The roadworks end at [at]: drawn from start to end until lifted. [kmh]: the limit
  /// that held there, for those without one of their own, or that had another one on an earlier drive.
  bool endRoadworks(LatLng at, {int? kmh}) =>
      _replaceOpen((r) => r.copyWith(end: at, way: _stretch.upTo(r, at), kmh: r.way.isEmpty ? r.kmh ?? kmh : kmh));

  final _stretch = WorksStretch();

  /// The sign of the open roadworks says that they are [meters] long.
  void lasts(int meters) => _stretch.lasts(meters);

  /// The way driven through the open roadworks up to [at].
  List<LatLng> driven(LatLng? at) {
    final r = openRoadworks;
    return r == null || at == null ? const [] : _stretch.upTo(r, at);
  }

  /// One fix in the open roadworks. They end where their sign said, with the limit that
  /// holds there ([kmh]).
  void drive(LatLng pos, double speedMs, {int? wayId, int? kmh}) {
    final r = openRoadworks;
    if (r != null && _stretch.drive(r, pos, speedMs, wayId)) endRoadworks(pos, kmh: kmh);
  }

  bool _replaceOpen(RoadReport Function(RoadReport) change) {
    final r = openRoadworks;
    if (r == null) return false;
    _list[_list.indexOf(r)] = change(r);
    _save();
    _onChange();
    return true;
  }

  RoadReport add(
    ReportKind kind,
    LatLng position, {
    int? kmh,
    bool ahead = false,
    bool announced = false,
    double? bearing,
  }) {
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
    if (kind == ReportKind.roadworks && !ahead) {
      _closeOpen();
      _stretch.begin(report);
    }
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
    _stretch.begin(_list[i] = r.copyWith(again: true, ahead: false, madeAt: _now(), kmh: kmh));
    _save();
    _onChange();
  }

  /// The driver sees the known roadworks [r] ahead: their mark stays, and the
  /// car is in them from there on.
  RoadReport expect(RoadReport r, int? kmh) {
    final again = r.copyWith(again: true, ahead: true, madeAt: _now(), kmh: kmh);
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
    _list[i] = _list[i].copyWith(position: to, way: const []); // their length is another one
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
      _closeOpen(except: old.id);
      reopen(old, r.kmh);
      return true;
    }
    _closeOpen();
    _stretch.begin(_list[_list.indexWhere((x) => x.id == id)] = r);
    _save();
    _onChange();
    return true;
  }

  /// The roadworks the driver means by "Baustelle weg": the nearest one at the
  /// car, a little ahead (up to [lookAhead] m, in the driving direction) or
  /// behind ([lookBehind] m), also anywhere along stretches that go on or
  /// were ended here. Those of the opposite carriageway are not meant. Null if
  /// there is none.
  RoadReport? nearestWorks(
    LatLng pos,
    double? heading, {
    double lookAhead = 400,
    double lookBehind = 150,
    double side = 100,
    Duration? freshFor,
  }) {
    RoadReport? best;
    var bestScore = double.infinity;
    for (final r in _list) {
      if (r.kind != ReportKind.roadworks) continue;
      if (freshFor != null && _now().difference(r.madeAt) <= freshFor) continue; // said just now
      if (!r.open && r.isOtherSide(heading)) continue;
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
    _lifted.remove(r.id);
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
    _lifted.add(id);
    _onRemoved?.call(id);
    _save();
    _onChange();
    return true;
  }

  /// Removes the closures and jams that lie behind the car: [behind] says if
  /// a point has been passed.
  void dropPassed(bool Function(LatLng point) behind) {
    final gone = [
      for (final r in _list)
        if (r.blocks && behind(r.position)) r.id,
    ];
    if (gone.isEmpty) return;
    _list.removeWhere((r) => gone.contains(r.id));
    _save();
    _onChange();
  }

  /// The navigation ends: closures and jams go, roadworks stay until lifted;
  /// where open ones end is not known, unless it was seen on an earlier drive.
  void clear() {
    if (_list.isEmpty) return;
    _list.removeWhere((r) => r.blocks);
    for (var i = 0; i < _list.length; i++) {
      if (_list[i].open) _list[i] = _list[i].left();
    }
    _save();
    _onChange();
  }

  /// One save after the other, so an older list never replaces a newer one.
  /// Each waits for the saved reports to be read: without them the list would
  /// overwrite them. If they cannot be read nothing is written; the next save
  /// takes along what is missing. One that fails does not stop the next.
  Future<void> _saving = Future.value();

  void _save() {
    _saving = _saving
        .then((_) async {
          if (!await (_reading ??= _read())) return;
          await _storage.setRoadReports([..._unreadable, for (final r in _list) r.encode()]);
        })
        .catchError((Object _) {});
  }
}
