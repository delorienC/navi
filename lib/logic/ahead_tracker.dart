import '../texts_accident.dart';
import '../texts_ahead.dart';
import '../texts_junction.dart';

/// What is ahead on the route.
enum AheadKind { limit, limitEnds, roadworks, closure, jam, accident, jamAccident, junction }

/// A place ahead on the route, [along] metres from the start of the route.
class AheadSpot {
  /// Same place, same key: found again on the next fix.
  final String key;
  final AheadKind kind;
  final double along;

  /// The limit (for [AheadKind.limit] and roadworks with a limit).
  final int? kmh;

  /// The driver entered it.
  final bool own;

  /// The limit in force before this one, null: unknown.
  final int? from;

  const AheadSpot(this.key, this.kind, this.along, {this.kmh, this.own = false, this.from});
}

/// A spot with its real distance from the car.
class AheadHint {
  final AheadSpot spot;
  final double distance;
  const AheadHint(this.spot, this.distance);

  /// Metres as the strip shows them: 10 m steps, at least 10.
  int get shownMeters => roundMeters(distance, 10);

  /// Metres as the voice says them: 10 m steps under 100 m, else 50 m.
  int get spokenMeters => distance < 100 ? roundMeters(distance, 10) : roundMeters(distance, 50);

  String get spoken {
    final m = spokenMeters;
    final k = spot.kmh;
    return switch (spot.kind) {
      AheadKind.limit => AheadTexts.speakLimit(k!, m),
      AheadKind.limitEnds => AheadTexts.speakLimitEnds(m),
      AheadKind.roadworks => k == null ? AheadTexts.speakRoadworks(m) : AheadTexts.speakRoadworksLimit(k, m),
      AheadKind.closure => AheadTexts.speakClosure(m),
      AheadKind.jam => AheadTexts.speakJam(m),
      AheadKind.accident => AccidentTexts.speakAccident(m),
      AheadKind.jamAccident => AccidentTexts.speakJamAccident(m),
      AheadKind.junction => JunctionTexts.spoken(m),
    };
  }

  String get shown {
    final m = shownMeters;
    final k = spot.kmh;
    return switch (spot.kind) {
      AheadKind.limit => AheadTexts.showLimit(k!, m),
      AheadKind.limitEnds => AheadTexts.showLimitEnds(m),
      AheadKind.roadworks => k == null ? AheadTexts.showRoadworks(m) : AheadTexts.showRoadworksLimit(k, m),
      AheadKind.closure => AheadTexts.showClosure(m),
      AheadKind.jam => AheadTexts.showJam(m),
      AheadKind.accident => '${AccidentTexts.titleAccident} ${AheadTexts.detail(m)}',
      AheadKind.jamAccident => '${AccidentTexts.titleJamAccident} ${AheadTexts.detail(m)}',
      AheadKind.junction => JunctionTexts.banner(m),
    };
  }

  /// The text of the small pill on the map in landscape. [large] (big text
  /// size): the word goes, the number and the distance stay.
  String capsuleText({bool large = false}) {
    final k = spot.kmh;
    if (spot.kind == AheadKind.limit && k != null) {
      return large ? '$k · $shownMeters m' : '${AheadTexts.titleLimit(k)} · $shownMeters m';
    }
    if (spot.kind == AheadKind.limitEnds) {
      return large ? '$shownMeters m' : '${AheadTexts.titleLimitEnds} · $shownMeters m';
    }
    return shown;
  }
}

/// [d] in steps of [step] metres, at least 10.
int roundMeters(double d, int step) {
  final r = (d / step).round() * step;
  return r < 10 ? 10 : r;
}

/// What one fix changes: the hints to show and at most one to say.
class AheadUpdate {
  final List<AheadHint> shown;
  final AheadHint? say;
  const AheadUpdate(this.shown, this.say);
}

/// The distance at which a hint comes, from the speed: up to 60 km/h 100 m,
/// up to 100 km/h 200 m, above 500 m. The step changes only with a margin of
/// 10 percent, so a speed hovering at a border does not flicker.
class AheadTracker {
  static const tiers = [100.0, 200.0, 500.0];
  static const _up = [66.0, 110.0]; // 60 and 100 km/h plus 10 percent
  static const _down = [54.0, 90.0]; // minus 10 percent

  int _tier = 0;
  final _seen = <String>{};
  final _active = <String, AheadSpot>{};
  final _unsaid = <String, double>{}; // key -> distance step at which it began
  final _delayed = <String>{}; // keys that had to wait for the voice

  /// The distance of the current step, for tests.
  double get trigger => tiers[_tier];

  /// Forgets everything (a new drive).
  void reset() {
    _tier = 0;
    _seen.clear();
    _active.clear();
    _unsaid.clear();
    _delayed.clear();
  }

  void _setTier(double kmh) {
    while (_tier < 2 && kmh > _up[_tier]) {
      _tier++;
    }
    while (_tier > 0 && kmh < _down[_tier - 1]) {
      _tier--;
    }
  }

  /// [spots] are the places ahead found on this fix. [speak] tells for a spot
  /// whether it may be said now (sound level, speed); a spot that may not stays
  /// unsaid and can still be said later. [busy]: the voice speaks (a turn comes
  /// first); a hint waits then. A hint that waited, or may not be said, is
  /// dropped from the saying once closer than half of its step.
  AheadUpdate update({
    required double along,
    required double speedMs,
    required List<AheadSpot> spots,
    bool Function(AheadSpot spot)? speak,
    bool busy = false,
  }) {
    _setTier(speedMs * 3.6);
    final byKey = {for (final s in spots) s.key: s};
    for (final key in _active.keys.toList()) {
      final s = byKey[key];
      if (s == null || s.along - along <= 0) {
        _active.remove(key);
        _unsaid.remove(key);
      } else {
        _active[key] = s;
      }
    }
    for (final s in spots) {
      final d = s.along - along;
      if (d <= 0 || d > tiers[_tier] || _seen.contains(s.key)) continue;
      _seen.add(s.key);
      _active[s.key] = s;
      _unsaid[s.key] = tiers[_tier];
    }
    final shown = [for (final s in _active.values) AheadHint(s, s.along - along)]
      ..sort((a, b) => a.distance.compareTo(b.distance));
    AheadHint? toSay;
    // A turn or a limit goes before the junction when both wait to be said.
    final order = [...shown]
      ..sort((a, b) => (a.spot.kind == AheadKind.junction ? 1 : 0) - (b.spot.kind == AheadKind.junction ? 1 : 0));
    for (final h in order) {
      final step = _unsaid[h.spot.key];
      if (step == null) continue;
      final allowed = speak == null || speak(h.spot);
      if (allowed && busy) _delayed.add(h.spot.key);
      if ((!allowed || _delayed.contains(h.spot.key)) && h.distance < step / 2) {
        _unsaid.remove(h.spot.key); // too late: never made up
      } else if (allowed && !busy && toSay == null) {
        toSay = h; // first seen closer than the step: the real distance
        _unsaid.remove(h.spot.key);
      }
    }
    return AheadUpdate(shown, toSay);
  }
}
