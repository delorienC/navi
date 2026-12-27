import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/own_trail.dart';

/// A saved stretch driven again with a new own limit replaces the old values
/// on the part that was driven: "Tempo 70" over a remembered 50 and 30.
/// Only the same direction counts, and only what lies close to the way driven;
/// what was not driven stays.
class TrailCover {
  /// A remembered place counts as covered within this distance of the way (m).
  static const near = 25.0;

  /// ... when it was driven within this angle of the way it was saved.
  static const sameWayGap = 60.0;

  /// Samples of an old stretch lie this far apart (m).
  static const step = 10.0;

  /// A remnant shorter than this (m) is dropped.
  static const minRemnant = 25.0;

  /// The line of a saved stretch: start, way, end.
  static List<LatLng> line(OwnTrail t) {
    final pts = [?t.from, ...t.path, ?t.to];
    return [
      for (var i = 0; i < pts.length; i++)
        if (i == 0 || distanceMeters(pts[i - 1], pts[i]) > 0.5) pts[i],
    ];
  }

  /// What is left of [old] after the way [fresh] was driven: null if [fresh]
  /// does not touch it (nothing changes), an empty list if all of it was
  /// driven, else the parts not driven, in order.
  static List<OwnTrail>? remnants(OwnTrail old, List<LatLng> fresh) {
    final pts = line(old);
    if (pts.length < 2 || fresh.length < 2) return null;
    final cum = cumulativeDistances(pts), fcum = cumulativeDistances(fresh);
    final samples = <({LatLng at, bool covered})>[];
    var any = false;
    for (var d = 0.0; ; d += step) {
      final last = d >= cum.last;
      final at = pointAlong(pts, cum, last ? cum.last : d);
      final ahead = pointAlong(pts, cum, math.min(cum.last, d + 10));
      final back = pointAlong(pts, cum, math.max(0, d - 10));
      final p = projectOnLine(at, fresh, fcum);
      // Before the start or past the end of the way driven nothing is covered:
      // the place next to where the new limit begins keeps its own value.
      final outside = p.along <= 0.5 || p.along >= fcum.last - 0.5;
      var covered = p.offset <= near && !outside;
      if (covered) {
        // The way the old stretch was driven here against the way driven now.
        final seg = p.segment.clamp(0, fresh.length - 2);
        covered =
            distanceMeters(back, ahead) > 1 &&
            angleBetween(bearingDegrees(back, ahead), bearingDegrees(fresh[seg], fresh[seg + 1])) <= sameWayGap;
      }
      any = any || covered;
      samples.add((at: at, covered: covered));
      if (last) break;
    }
    if (!any) return null;
    final parts = <OwnTrail>[];
    var run = <LatLng>[];
    void close() {
      if (run.length >= 2 && distanceMeters(run.first, run.last) >= minRemnant) {
        final first = run.first == samples.first.at ? old.from : null;
        final end = run.last == samples.last.at ? old.to : null;
        parts.add(
          old.copyWith(
            from: first ?? run.first,
            to: end ?? run.last,
            path: [for (var i = 0; i < run.length; i += 2) run[i]],
          ),
        );
      }
      run = [];
    }

    for (final s in samples) {
      s.covered ? close() : run.add(s.at);
    }
    close();
    return parts;
  }
}
