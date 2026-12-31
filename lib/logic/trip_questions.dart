import '../services/own_trail.dart';
import 'road_report.dart';
import 'speed_watch.dart';
import 'trip_review.dart';

/// Questions that wait for the end of the drive: a sign the camera did not put in, and
/// roadworks it did not find any more.
extension TripQuestions on TripReview {
  /// "Ja": the limit is saved where the sign stands. "Ist weg": it stays deleted.
  void yes(TripItem item) {
    if (item.entry.kind == TripKind.asked) return change(item, item.what);
    controller.reports.remove(item.entry.ref!);
    final (_, trails) = _saved(item);
    controller.limits.swapTrails([
      for (final t in controller.limits.savedTrails)
        if (trails.any((x) => x.encode() == t.encode())) t,
    ], const []);
    confirm(item);
  }

  /// "Nein": nothing is saved. "Noch da": the roadworks come back with their limit, seen
  /// on this drive.
  void no(TripItem item) {
    final (works, trails) = _saved(item);
    if (works != null && controller.reports.restore(works)) {
      controller.reports.confirm(works.id);
      controller.limits.restoreStretches(trails);
    }
    confirm(item);
  }

  static (RoadReport?, List<OwnTrail>) _saved(TripItem item) {
    final saved = item.entry.saved;
    if (item.entry.kind != TripKind.gone || saved.isEmpty) return (null, const []);
    return (RoadReport.decode(saved.first), [for (final t in saved.skip(1)) ?OwnTrail.decode(t)]);
  }
}
