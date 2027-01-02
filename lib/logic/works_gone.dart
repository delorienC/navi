import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/seen_sign.dart';
import 'navi_controller.dart';
import 'road_report.dart';
import 'sign_sightings.dart';
import 'speed_watch.dart';
import 'trip_inputs.dart';

/// Notices that saved roadworks are gone: the car has passed their mark, the camera saw
/// well all the way, and there was no sign of them. Then they are deleted without a
/// question on the road; after the drive the driver is asked whether they are really gone.
class WorksGone {
  /// The camera has to see the road from this far (m) before the mark, to this far behind
  /// it: the driver said the roadworks near their sign, not at it.
  static const _from = 300.0, _least = 150.0, _behind = 100.0;

  /// The car passes the mark if it comes this close (m), driving that way (degrees).
  static const _near = 30.0, _sameWay = 60.0;

  /// Without a good picture for longer than this (m) a sign may have been missed.
  static const _blind = 60.0;

  /// Made or confirmed on this drive.
  static const _fresh = Duration(minutes: 15);

  final void Function() _told;

  /// [told]: some were deleted just now.
  WorksGone(this._told);

  final _passes = <String, _Pass>{};
  LatLng? _picture;

  void clear() {
    _passes.clear();
    _picture = null;
  }

  /// A good picture of the road at [at], in which all signs were looked for.
  void picture(LatLng? at) => _picture = at ?? _picture;

  /// [read]: signs that were just read; [lost]: that went by without being read.
  void signs(Iterable<SignSighting> read, Iterable<SignSighting> lost) {
    if (lost.any((s) => s.pictures >= 2)) return _spoil((_) => true);
    for (final what in read.map((s) => s.what).nonNulls) {
      _spoil((r) => what.sign == SeenSign.roadworks || (what.kmh != null && what.kmh == r.kmh));
    }
  }

  void _spoil(bool Function(RoadReport r) where) {
    for (final p in _passes.values) {
      p.unsure = p.unsure || where(p.works);
    }
  }

  /// The car is at a new place.
  void drive(NaviController c) {
    final me = c.me, heading = c.heading, picture = _picture;
    if (me == null || heading == null) return;
    final blind = picture == null || distanceMeters(picture, me) > _blind;
    for (final r in c.reports.all) {
      final away = distanceMeters(r.position, me), known = _passes[r.id];
      if (away > _from) {
        _passes.remove(r.id);
      } else if (known == null) {
        final along = _along(r);
        if (along == null || r.open || r.ahead || c.tripInputs.clock.difference(r.madeAt) < _fresh) continue;
        _passes[r.id] = _Pass(r, along)..unsure = blind || away < _least;
      } else {
        known.unsure = known.unsure || blind || r.open || r.madeAt != known.works.madeAt;
        if (away <= _near && angleBetween(heading, known.along) <= _sameWay) known.passed = true;
        if (!known.passed || away < _behind) continue;
        // Kept until the car is far away: it is not begun again from here, nor by the
        // changes that deleting makes.
        final gone = !known.unsure;
        known.unsure = true;
        if (gone) _delete(c, r, known.along);
      }
    }
  }

  /// The direction in which one drives into [r], null if it was not saved.
  static double? _along(RoadReport r) {
    final end = r.end;
    if (r.kind != ReportKind.roadworks) return null;
    return r.bearing ?? (end != null && distanceMeters(r.position, end) >= 20 ? bearingDegrees(r.position, end) : null);
  }

  void _delete(NaviController c, RoadReport r, double along) {
    final limits = c.limits, kmh = r.kmh;
    final trails = kmh == null ? null : limits.forgetStretches(r.position, kmh);
    // Their limit began to hold again at the mark: it goes with them.
    if (trails != null && trails.isNotEmpty && limits.own.active && limits.own.sign == kmh) {
      limits.release();
      limits.forgetStretches(r.position, kmh!); // what was driven of it just now
    }
    c.reports.remove(r.id);
    c.tripInputs.add(
      TripKind.gone,
      r.position,
      along,
      ref: r.id,
      saved: [r.encode(), for (final t in trails ?? const []) t.encode()],
    );
    _told();
  }
}

/// Saved roadworks the car is passing.
class _Pass {
  final RoadReport works;
  final double along;

  /// Their sign, or one that was not read, was there, or the camera did not see all.
  bool unsure = false;
  bool passed = false;

  _Pass(this.works, this.along);
}
