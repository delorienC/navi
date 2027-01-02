part of 'speed_watch.dart';

/// What the open limit has compared and replaced so far.
class CoverState {
  int seen = 0; // path points of the open stretch already compared
  Future<void> chain = Future.value(); // the changes to the saved stretches, in order
  List<OwnTrail> old = const []; // saved stretches it replaced, as they were
  bool told = false; // the driver knows that other values went
  List<OwnTrail> added = const []; // and the remnants made from them
  void reset() {
    seen = 0;
    old = const [];
    added = const [];
    told = false;
  }
}

/// A limit the driver sets and drives replaces the remembered values on the
/// stretch driven (same direction only): "Tempo 70" over a remembered 50 and
/// 30 removes both on that stretch, from the saved stretches, the map and the
/// hints. What was not driven, the other direction and side roads stay.
extension SpeedWatchReplace on SpeedWatch {
  /// The new limit must have been driven this far (m) before it replaces
  /// anything: "zurück" right after setting it loses nothing.
  static const minDriven = 60.0;

  /// How far the car has driven since [at] (null: since it spoke just now).
  double drivenSince(DateTime? at) => _track.back(0, time: at)?.driven ?? 0;

  /// The road the car is on, null if unknown.
  int? wayId(LatLng pos, double? heading) => _limits?.wayIdAt(pos, heading);

  /// Whether the car is on a public road and not in a car park or a yard;
  /// null if the roads around are not known.
  bool? onStreet(LatLng pos, double? heading) => _limits?.openAt(pos, heading);

  /// Looks at the way driven with the limit in force: replaces what it covers.
  void _replaceOld() {
    final t = _trail, here = _pos;
    if (_townHolds) return; // limits set inside the town stay and win over its 50
    if (t == null || here == null || !own.active || _fromMemory != null || t.path.length == _cover.seen) return;
    _cover.seen = t.path.length;
    final fresh = [?t.from, ...t.path, here];
    if (fresh.length < 2 || cumulativeDistances(fresh).last < minDriven) return;
    final removed = <OwnTrail>[], added = <OwnTrail>[];
    for (final old in _saved) {
      if (_isTownStretch(old, _gates)) continue;
      if (old.kmh == t.kmh && old.window == t.window) continue; // the same: confirmed, it stays
      final parts = TrailCover.remnants(old, fresh);
      if (parts == null) continue;
      removed.add(old);
      added.addAll(parts);
    }
    if (removed.isEmpty) return;
    // The same stretch is cut again and again while the car drives along it:
    // only its first form comes back with "zurück", only its last one goes.
    final cut = {for (final a in _cover.added) a.encode()}, gone = {for (final o in removed) o.encode()};
    _cover.old = [
      ..._cover.old,
      for (final o in removed)
        if (!cut.contains(o.encode())) o,
    ];
    _cover.added = [
      for (final a in _cover.added)
        if (!gone.contains(a.encode())) a,
      ...added,
    ];
    _swapSaved(removed, added);
    if (_cover.told || removed.every((o) => o.kmh == t.kmh)) return;
    _cover.told = true;
    _onReplaced?.call(t.kmh);
  }

  /// "zurück" after the new limit: what it replaced comes back.
  void restoreReplaced() {
    if (_cover.old.isEmpty) return;
    final back = _cover.old, gone = _cover.added;
    _cover.reset();
    _swapSaved(gone, back);
  }

  /// "zurück" after the limit in force: its stretch is not kept.
  void dropOpenStretch() => _trail = null;

  /// Removes [out] and adds [into], on the map and on the device.
  void _swapSaved(List<OwnTrail> out, List<OwnTrail> into) {
    _saved = [
      for (final s in _saved)
        if (!out.any((o) => o.encode() == s.encode())) s,
      ...into,
    ];
    _remembered = [
      for (final r in _remembered)
        if (!out.any((o) => o.encode() == r.trail.encode())) r,
    ];
    final route = _route;
    // One change after the other: a later one must not be undone by an earlier.
    // One that fails does not stop the next.
    _cover.chain = _cover.chain
        .then((_) async {
          for (final o in out) {
            await _storage.dropOwnTrail(o);
          }
          for (final i in into) {
            await _storage.addOwnTrail(i);
          }
          await loadMarks();
          if (_free) return _loadFreeMemory();
          if (route != null && _route == route) return _loadRemembered(route);
        })
        .catchError((Object _) {});
    _onChange();
  }

  /// The saved stretches of [kmh] that begin at [at]: the limit of roadworks.
  List<OwnTrail> forgetStretches(LatLng at, int kmh) {
    final gone = [
      for (final s in _saved)
        if (s.kmh == kmh && s.from != null && distanceMeters(s.from!, at) <= 60) s,
    ];
    if (gone.isNotEmpty) _swapSaved(gone, const []);
    return gone;
  }

  /// Puts forgotten stretches back ("zurück").
  void restoreStretches(List<OwnTrail> back) {
    if (back.isNotEmpty) _swapSaved(const [], back);
  }
}
