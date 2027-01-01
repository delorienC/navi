import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../../services/geo_math.dart';
import '../limit_turn.dart';
import '../turn_detector.dart';
import 'road_sign.dart';
import 'sign_kind.dart';

class _Run {
  final SignKind kind;
  final int length;
  double driven;

  /// Nothing tells how long it holds: [length] is only how long it is shown.
  final bool guessed;

  /// What it warns of begins so far (m) behind the sign, null if nothing tells.
  final int? begins;
  _Run(this.kind, this.length, this.driven, {this.guessed = false, this.begins});
}

/// The signs with a length that hold now ("Wild 1,2 km"): each begins at its
/// sign, counts down with the way driven and ends after its length, at a turn
/// or when the route is left, like a limit. One per kind.
///
/// A warning without a length is shown for a while, too: it stands before what it
/// warns of.
class SignRuns {
  /// A sign passed within this distance (m) begins to hold.
  static const reach = 30.0;

  /// Only this far from a sign does the next pass count again (m).
  static const _rearm = 200.0;

  /// How far (m) a warning without a length is shown behind its sign.
  static const warned = 500, warnedInTown = 200;

  /// The warned light is reached within this distance (m).
  static const _atLight = 20.0;

  final _runs = <int, _Run>{};
  final _passed = <int, LatLng>{};
  final _turns = TurnDetector();
  LatLng? _pos;
  bool _offRoute = false, _inTown = false;

  /// Metres still to go, by sign id.
  Map<int, double> get left => {
    for (final e in _runs.entries)
      if (!e.value.guessed) e.key: e.value.length - e.value.driven,
  };

  /// The warnings shown for a while, the newest last, by sign id: how far (m) ahead it
  /// begins what they warn of; null if nothing tells, or if the car is there.
  Map<int, double?> get warnings => {
    for (final e in _runs.entries)
      if (e.value.guessed)
        e.key: switch (e.value.begins) {
          final begins? when begins > e.value.driven => begins - e.value.driven,
          _ => null,
        },
  };

  /// True while the car looks for the light it was warned of.
  bool get awaitsLight => _runs.values.any((r) => r.guessed && r.kind == SignKind.trafficLight);

  /// The car is at [lights]: nobody has to be warned of them any more.
  /// One right behind the sign is not the one it warns of.
  void atLights(Iterable<LatLng> lights) {
    final pos = _pos;
    if (pos == null || !lights.any((l) => distanceMeters(l, pos) <= _atLight)) return;
    bool there(_Run r) => r.driven >= math.max(2 * _atLight, (r.begins ?? 0) / 2);
    _runs.removeWhere((_, r) => r.guessed && r.kind == SignKind.trafficLight && there(r));
  }

  /// [sign] holds from its place on; the car may have driven on already. [begins]: what
  /// it tells of is so far (m) ahead of it, as the plate below it says.
  /// [shownFor]: how long it is shown, if nothing else tells.
  void start(RoadSign sign, {int? begins, int? shownFor}) {
    final known = sign.length;
    final shown = shownFor ?? (_inTown ? warnedInTown : warned);
    final length = begins == null
        ? known ?? (sign.kind.warns || shownFor != null ? shown : null)
        : begins + (sign.kind.atOnePlace ? 0 : known ?? shown);
    if (length == null) return;
    _runs.removeWhere((_, r) => r.kind == sign.kind);
    _passed[sign.id] = sign.at;
    final pos = _pos;
    final driven = pos == null ? 0.0 : distanceMeters(sign.at, pos);
    if (driven >= length) return;
    _runs[sign.id] = _Run(sign.kind, length, driven, guessed: begins != null || known == null, begins: begins);
    // A turn that has begun still ends a sign with a length that holds already.
    if (_runs.values.every((r) => r.guessed) || !_runs[sign.id]!.guessed) _turns.markStart();
  }

  /// The bans that [kind] lifts hold no longer. Where all end, so do the warnings.
  void _end(SignKind kind) =>
      _runs.removeWhere((_, r) => kind.ends.contains(r.kind) || (r.guessed && kind == SignKind.allEnd));

  /// [sign] was said just now. The car is past it already, maybe farther than
  /// [reach]; one still ahead ends the bans when the car is there.
  void said(RoadSign sign) {
    final pos = _pos, bearing = sign.bearing;
    if ((sign.kind.ends.isEmpty && !sign.kind.warns) || pos == null) return;
    final ahead = bearing != null && angleBetween(bearing, bearingDegrees(pos, sign.at)) < 90;
    if (ahead && distanceMeters(pos, sign.at) > 5) return;
    if (sign.kind.warns) return start(sign);
    _passed[sign.id] = sign.at;
    _end(sign.kind);
  }

  /// The sign moved [meters] back (less than 0: forward): that much more has
  /// been driven.
  void movedBack(int id, double meters) => _runs[id]?.driven += meters;

  void remove(int id) => _runs.remove(id);

  void clear() {
    _runs.clear();
    _passed.clear();
    _turns.reset();
    _pos = null;
    _offRoute = false;
  }

  /// One fix. [route] and [along] while navigating.
  void drive(
    List<RoadSign> signs,
    LatLng pos,
    double? heading, {
    required double speedMs,
    RouteResult? route,
    double along = 0,
    bool offRoute = false,
    int? wayId,
    bool inTown = false,
  }) {
    _inTown = inTown;
    final last = _pos;
    if (last != null && speedMs < 1) return; // standing: the GPS wanders
    final onRoute = route != null && !offRoute;
    final turned = !onRoute && _turns.update(pos, speedMs, wayId: wayId);
    final leftRoute = offRoute && !_offRoute;
    _pos = pos;
    _offRoute = offRoute;
    final step = last == null ? 0.0 : distanceMeters(last, pos);
    _runs.removeWhere((_, r) {
      r.driven += step;
      if (r.driven >= r.length || turned || leftRoute) return true;
      return onRoute && passedTurn(route.steps, along - r.driven, along) != null;
    });
    _passed.removeWhere((_, at) => distanceMeters(at, pos) > _rearm);
    if (last != null) _pass(signs, last, pos, heading);
  }

  void _pass(List<RoadSign> signs, LatLng from, LatLng to, double? heading) {
    final line = [from, to];
    final along = cumulativeDistances(line);
    if (along.last < 1) return;
    for (final s in signs) {
      if ((s.length == null && s.begins == null && s.kind.ends.isEmpty && !s.kind.warns) ||
          _passed.containsKey(s.id) ||
          !RoadSign.sameWay(s.bearing, heading)) {
        continue;
      }
      final off = distanceMeters(to, s.at);
      if (off > along.last + reach) continue;
      // Still ahead: it begins when the car is there.
      if (off > 5 && angleBetween(bearingDegrees(from, to), bearingDegrees(to, s.at)) < 90) continue;
      if (projectOnLine(s.at, line, along).offset > reach) continue;
      if (s.kind.ends.isEmpty) {
        start(s, begins: s.begins);
      } else {
        _passed[s.id] = s.at;
        _end(s.kind);
      }
    }
  }
}
