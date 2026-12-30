import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/accident_spots.dart';
import '../services/geo_math.dart';
import '../texts_caution.dart';
import 'ahead_tracker.dart';
import 'hazard_watch.dart';
import 'navi_controller.dart';

/// A place with many accidents ahead, [meters] from the car; [first] metres
/// when the hint began.
class CautionHint {
  final LatLng at;
  final double meters;
  final double first;
  const CautionHint(this.at, this.meters, this.first);

  /// Metres as the strip shows them, null at the place itself.
  int? get shownMeters => meters < 5 ? null : roundMeters(meters, 10);
}

/// The hint to be especially careful: before places with many accidents and
/// where the limit falls a lot. It comes seldom, else nobody listens to it.
class CautionWatch {
  /// After a hint this long none of the same kind.
  static const rest = Duration(minutes: 3);

  /// The way ahead may be unknown for this many fixes before the hint goes:
  /// one bad fix does not end it.
  static const patience = 4;

  /// The limit falls a lot from this difference on (km/h).
  static const strongDrop = 40;

  final AccidentSpots _spots;
  CautionWatch([AccidentSpots? spots]) : _spots = spots ?? AccidentSpots.instance;

  /// The driver's choice in the settings.
  bool on = true;

  CautionHint? _hint;
  bool _unsaid = false;
  int _lost = 0; // fixes in a row without the way to the place
  LatLng? _last;
  final _told = <LatLng>{};
  DateTime? _lastSpot, _lastDrop;

  /// limit spot -> was it a strong drop when its hint began?
  final _drops = <String, bool>{};

  /// The place with many accidents to show now, or null.
  CautionHint? get hint => on ? _hint : null;

  void reset() {
    _hint = null;
    _last = null;
    _lost = 0;
    _unsaid = false;
    _told.clear();
    _drops.clear();
    _lastSpot = _lastDrop = null;
  }

  static bool _resting(DateTime? last, DateTime now) => last != null && now.difference(last) < rest;

  /// One fix of [c]: what to say about a place with many accidents, null for
  /// nothing. [busy]: the voice speaks.
  String? feed(NaviController c, {required bool busy}) {
    final me = c.me;
    if (!on || me == null || !(c.engine?.route.mode ?? c.mode).motor) {
      _hint = null;
      return null;
    }
    _spots.load();
    _follow(c, me);
    if (_hint == null) _find(c, me);
    final h = _hint;
    if (h == null || !_unsaid || busy || _lost > 0) return null;
    _unsaid = false;
    return h.meters < HazardWatch.tooLate ? null : CautionTexts.spoken(roundMeters(h.meters, h.meters < 100 ? 10 : 50));
  }

  /// The hint shown, one fix later. Without a way to its place the metres
  /// driven are taken off, for a few fixes.
  void _follow(NaviController c, LatLng me) {
    final old = _hint, last = _last;
    _last = me;
    if (old == null) return;
    final known = c.way.ahead(old.at, null);
    _lost = known == null ? _lost + 1 : 0;
    final m = known ?? old.meters - (last == null ? 0 : distanceMeters(last, me));
    _hint = _lost > patience || m < -AccidentSpots.radius ? null : CautionHint(old.at, m, old.first);
  }

  void _find(NaviController c, LatLng me) {
    final now = c.limits.clock;
    if (_resting(_lastSpot, now)) return;
    final reach = (c.speed * HazardWatch.seconds).clamp(HazardWatch.nearest, HazardWatch.farthest);
    for (final at in _spots.near(me)) {
      if (_told.contains(at)) continue;
      final m = c.way.ahead(at, null);
      if (m == null || m < HazardWatch.tooLate || m > reach || m > (_hint?.meters ?? reach)) continue;
      _hint = CautionHint(at, m, m);
      _lost = 0;
    }
    final found = _hint;
    if (found == null) return;
    _told.add(found.at);
    _lastSpot = now;
    _unsaid = true;
  }

  /// Notes the limits whose hints begin on this fix at [now]: a strong drop is
  /// one while the car is too fast for it, and stays one while it brakes.
  void noteLimits(List<AheadHint> hints, double speedMs, DateTime now) {
    for (final h in hints) {
      final kmh = h.spot.kmh, from = h.spot.from;
      if (h.spot.kind != AheadKind.limit || kmh == null || _drops.containsKey(h.spot.key)) continue;
      final strong =
          on &&
          from != null &&
          from - kmh >= strongDrop &&
          isOverLimit(kmh: speedMs * 3.6, limit: kmh, wasOver: false) &&
          !_resting(_lastDrop, now) &&
          !_resting(_lastSpot, now);
      _drops[h.spot.key] = strong;
      if (strong) _lastDrop = now;
    }
  }

  /// Is the limit of [h] one that falls a lot?
  bool isStrong(AheadHint h) => on && (_drops[h.spot.key] ?? false);

  /// What the voice says for [h].
  String spoken(AheadHint h) => isStrong(h) ? CautionTexts.spokenLimit(h.spot.kmh!, h.spokenMeters) : h.spoken;
}
