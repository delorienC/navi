part of 'speed_watch.dart';

/// The stretch of the own limit: opened when it begins, saved when it ends.
extension SpeedWatchTrails on SpeedWatch {
  /// Forgets a saved stretch at once on the map and on the device.
  void _forget(OwnTrail t) {
    _saved = [
      for (final s in _saved)
        if (!sameStretch(s, t)) s,
    ];
    unawaited(_afterStorage(_storage.removeOwnTrail(t)));
  }

  void _openTrail({LatLng? from}) {
    final sign = own.sign, limit = own.setLimit;
    if (sign == null || limit == null) return;
    final start = from ?? _pos;
    _limitFrom = _odometer - (start == null ? 0 : _track.drivenSince(start));
    _trail = OpenTrail(sign, limit.kmh ?? -1, _roadClass, start, _now(), own.window)..length = _length;
    // Begun behind the car ("minus"): the way since then belongs to it.
    if (start != null) _track.since(start).forEach(_trail!.record);
    _cover.reset();
  }

  /// Saves the stretch that ends at [at] on the device; [turned]: a turn ended it.
  void _closeTrail(LatLng? at, {bool turned = false}) {
    final t = _trail;
    _trail = null;
    if (t == null) return;
    final known = _known(t);
    var saved = OwnTrail(
      sign: t.sign,
      kmh: t.kmh,
      roadClass: t.roadClass,
      from: t.from,
      to: at,
      startedAt: t.startedAt,
      endedAt: _now(),
      path: t.path,
      window: t.window,
      length: t.length,
      exit: t.exit,
      turned: turned,
    );
    // The same value said again: a confirmation, not a second stretch.
    if (known != null) {
      final joined = _joined(known, saved);
      if (joined == null) return;
      saved = joined;
      _swapSaved([known], const []);
    }
    _saved = [
      for (final s in _saved)
        if (!sameStretch(s, saved)) s,
      saved,
    ];
    final keep = saved;
    // After the changes under way: a later one must not be undone by an earlier.
    _cover.chain = _cover.chain.then((_) => _afterStorage(_storage.addOwnTrail(keep)));
  }

  /// The own limit is off: close its stretch and forget the saved value.
  void _ended(LatLng? at, {bool turned = false}) {
    _since = null;
    _seen.clear();
    _closeTrail(at, turned: turned);
    _length = null;
    unawaited(_storage.clearOwnLimit());
  }
}
