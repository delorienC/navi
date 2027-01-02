import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import 'road_report.dart';
import 'road_reports.dart';
import 'turn_detector.dart';

/// Roadworks the driver announced ahead: "Baustelle 2 Kilometer voraus".
///
/// On a route the mark is set at once, that far ahead on the route, counted
/// from the place where the driver spoke. Without a route nothing is guessed:
/// the roadworks are noted and entered when the way has been driven; a turn
/// before that drops the note. An announced mark does not start at the car and
/// holds no limit until the car has reached it.
class WorksAhead {
  /// A mark closer to the car than this (m) is put this far ahead of it.
  static const minAhead = 30.0;

  /// The car counts as arrived at a mark within this distance (m), or when it
  /// has passed it on the route.
  static const arriveNear = 40.0;
  static const _routeNear = 150.0;

  final RoadReports _reports;
  final _turns = TurnDetector();
  _Note? _note;
  LatLng? _last;
  final void Function() _onChange;

  /// The limit of the driver that holds now.
  final int? Function() _limit;

  WorksAhead(this._reports, this._onChange, [this._limit = _none]);
  static int? _none() => null;
  int? get limit => _limit();

  /// Roadworks noted without a route, [meters] still to drive; null if none.
  double? get noted => _note == null ? null : _note!.meters - _note!.driven;

  /// Puts the roadworks [meters] ahead of the place where the driver spoke, a
  /// distance [driven] ago. Returns the mark, or null when there is no route
  /// or it ends before the place: then the roadworks are only noted.
  RoadReport? announce(int meters, double driven, {RouteResult? route, double along = 0, LatLng? here, int? kmh}) {
    if (route != null) {
      final target = (along - driven + meters).clamp(along + minAhead, double.infinity);
      if (target <= route.lineLength - minAhead) {
        _note = null;
        LatLng at(double m) => pointAlong(route.points, route.cumulative, m);
        final bearing = bearingDegrees(at(target - 8), at(target + 8));
        // Marked there before: a confirmation. The distance said is a guess.
        final known = _reports.knownWorks(at(target), bearing, (meters * 0.15).clamp(60, 300).toDouble());
        if (known != null && !known.open) return _reports.expect(known, kmh);
        return _reports.add(ReportKind.roadworks, at(target), kmh: kmh, ahead: true, bearing: bearing);
      }
    }
    _turns.reset();
    _turns.markStart();
    _last = here;
    _note = _Note(meters.toDouble(), driven, kmh);
    _onChange();
    return null;
  }

  /// Takes back the noted roadworks.
  void cancelNote() {
    if (_note == null) return;
    _note = null;
    _onChange();
  }

  /// One fix: marks the car has reached become real, noted roadworks are
  /// entered when driven, and a turn drops them.
  void feed(LatLng pos, {RouteResult? route, double along = 0, double speedMs = 0, int? wayId}) {
    for (final r in _reports.all) {
      if (!r.ahead) continue;
      var reached = distanceMeters(pos, r.position) <= arriveNear;
      if (!reached && route != null) {
        final p = projectOnLine(r.position, route.points, route.cumulative);
        reached = p.offset <= _routeNear && along >= p.along - 10;
      }
      if (reached) _reports.reach(r.id);
    }
    _reports.drive(pos, speedMs, wayId: wayId, kmh: _limit());
    final n = _note;
    if (n == null) return;
    final last = _last;
    _last = pos;
    if (last != null) {
      final step = distanceMeters(last, pos);
      if (step < 250) n.driven += step;
    }
    if (_turns.update(pos, speedMs, wayId: wayId)) {
      _note = null; // the driver turned off: the note lapses
      _onChange();
      return;
    }
    if (n.driven >= n.meters) {
      _note = null;
      _reports.add(ReportKind.roadworks, pos, kmh: n.kmh, announced: true);
    }
  }
}

class _Note {
  final double meters;
  double driven;
  final int? kmh;
  _Note(this.meters, this.driven, this.kmh);
}
