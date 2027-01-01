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
  _Run(this.kind, this.length, this.driven);
}

/// The signs with a length that hold now ("Wild 1,2 km"): each begins at its
/// sign, counts down with the way driven and ends after its length, at a turn
/// or when the route is left, like a limit. One per kind.
class SignRuns {
  /// A sign passed within this distance (m) begins to hold.
  static const reach = 30.0;

  /// Only this far from a sign does the next pass count again (m).
  static const _rearm = 200.0;

  final _runs = <int, _Run>{};
  final _passed = <int, LatLng>{};
  final _turns = TurnDetector();
  LatLng? _pos;
  bool _offRoute = false;

  /// Metres still to go, by sign id.
  Map<int, double> get left => {for (final e in _runs.entries) e.key: e.value.length - e.value.driven};

  /// [sign] holds from its place on; the car may have driven on already.
  void start(RoadSign sign) {
    final length = sign.length;
    if (length == null) return;
    _runs.removeWhere((_, r) => r.kind == sign.kind);
    _passed[sign.id] = sign.at;
    final pos = _pos;
    final driven = pos == null ? 0.0 : distanceMeters(sign.at, pos);
    if (driven >= length) return;
    _runs[sign.id] = _Run(sign.kind, length, driven);
    _turns.markStart();
  }

  /// The bans that [kind] lifts hold no longer.
  void _end(SignKind kind) => _runs.removeWhere((_, r) => kind.ends.contains(r.kind));

  /// [sign] was said just now. The car is past it already, maybe farther than
  /// [reach]; one still ahead ends the bans when the car is there.
  void said(RoadSign sign) {
    final pos = _pos, bearing = sign.bearing;
    if (sign.kind.ends.isEmpty || pos == null) return;
    final ahead = bearing != null && angleBetween(bearing, bearingDegrees(pos, sign.at)) < 90;
    if (ahead && distanceMeters(pos, sign.at) > 5) return;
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
  }) {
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
      if ((s.length == null && s.kind.ends.isEmpty) ||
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
        start(s);
      } else {
        _passed[s.id] = s.at;
        _end(s.kind);
      }
    }
  }
}
