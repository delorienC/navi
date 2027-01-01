part of 'speed_watch.dart';

/// The own limits on the map, and what a limit said once more means.
extension SpeedWatchMarks on SpeedWatch {
  /// Changes all that is saved of limits and town borders, and takes it up.
  Future<void> changeMarks(SavedMarks Function(SavedMarks now) change) {
    _gateEdits++;
    return _afterStorage(_storage.changeMarks(change));
  }

  /// The own limits to show as signs on the map: the saved stretches and the
  /// one in force now, each at its start.
  List<OwnMark> get marks {
    final t = _trail;
    // A stretch being driven over with another value is cut at the car: what
    // is left of it gets its sign only when that is over, else it would run
    // along behind the car.
    final cut = {
      if (t != null)
        for (final a in _cover.added) a.encode(),
    };
    final marks = ownMarks(
      cut.isEmpty
          ? _saved
          : [
              for (final s in _saved)
                if (!cut.contains(s.encode())) s,
            ],
      currentFrom: repeats ? null : t?.from,
      currentKmh: own.active ? t?.kmh : null,
      currentWindow: t?.window,
    );
    // The town's 50 and its end are shown by the town sign at the border.
    return [
      for (final m in marks)
        if (!((m.kmh == SpeedWatchTown.townKmh || m.kmh < 0) &&
            _gates.any((g) => distanceMeters(g.at, m.at) <= SpeedWatchGates.markHides)))
          m,
    ];
  }

  /// True if the limit in force was saved here before: the driver confirmed
  /// it, there is nothing new to mark.
  bool get repeats {
    final t = _trail;
    return t != null && own.active && _known(t) != null;
  }

  /// The saved stretch with the value of [t] on which [t] began, or close to
  /// whose sign, in the same direction.
  OwnTrail? _known(OpenTrail t) {
    final from = t.from;
    if (from == null) return null;
    final course = _track.bearingAt(from) ?? _heading;
    for (final s in _saved) {
      if (s.kmh != t.kmh || s.window != t.window || s.from == null) continue;
      final line = TrailCover.line(s);
      if (line.length < 2) continue;
      final lengths = cumulativeDistances(line), p = projectOnLine(from, line, lengths);
      final near = p.offset <= TrailCover.near || distanceMeters(from, s.from!) <= repeatWithin(_speedMs);
      if (!near) continue;
      final a = pointAlong(line, lengths, math.max(0, p.along - 10)), b = pointAlong(line, lengths, p.along + 10);
      // Past its end it is a new beginning.
      if (p.along >= lengths.last - 1 && distanceMeters(from, line.last) > TrailCover.near) continue;
      if (course == null ||
          distanceMeters(a, b) < 1 ||
          angleBetween(course, bearingDegrees(a, b)) <= TrailCover.sameWayGap) {
        return s;
      }
    }
    return null;
  }

  /// [t], driven once more on the stretch [old] of the same value: the sign
  /// stays where it was, the stretch grows if it was driven on past its end.
  /// Null if it ended within [old]: then nothing changes.
  OwnTrail? _joined(OwnTrail old, OwnTrail t) {
    final line = TrailCover.line(old), lengths = cumulativeDistances(line);
    final to = t.to, from = t.from!;
    if (to == null) return null;
    final end = projectOnLine(to, line, lengths);
    if (end.offset <= TrailCover.near && end.along < lengths.last - 1) return null;
    final start = projectOnLine(from, line, lengths).along;
    return OwnTrail(
      sign: t.sign,
      kmh: t.kmh,
      roadClass: t.roadClass,
      from: old.from,
      to: to,
      startedAt: t.startedAt,
      endedAt: t.endedAt,
      path: [
        for (var i = 0; i < line.length; i++)
          if (lengths[i] < start) line[i],
        from,
        ...t.path,
      ],
      window: t.window,
      length: t.length ?? old.length,
      exit: t.exit && old.exit,
      turned: t.turned,
    );
  }
}
