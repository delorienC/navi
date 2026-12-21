import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/routing_service.dart';
import 'detour.dart';
import 'road_report.dart';

/// What came of a closure or jam the driver reported.
enum BlockOutcome {
  /// A new route that avoids it is in use.
  rerouted,

  /// The report is drawn, but every route the server knows passes it.
  noDetour,

  /// The routing server could not be asked; the old route stays.
  failed,

  /// The destination is closer than the point would be: nothing to avoid.
  tooClose,

  /// There is no navigation.
  notNavigating,
}

/// The driver reports a closure or a jam ahead on [route]: the point is put on
/// the route [reportAhead] metres in front, drawn on the map, and a new route
/// that keeps clear of all such points is asked for. [apply] takes the new
/// route; [stillValid] says whether the navigation is the same one afterwards.
Future<BlockOutcome> reportBlockedRoad({
  required ReportKind kind,
  required RoadReports reports,
  required RoutingService router,
  required RouteResult? route,
  required LatLng? destination,
  required LatLng? me,
  required double along,
  required double? heading,
  required bool Function() stillValid,
  required void Function(RouteResult route) apply,
}) async {
  if (route == null || destination == null || me == null) return BlockOutcome.notNavigating;
  final point = pointAhead(route, along);
  if (point == null) return BlockOutcome.tooClose;
  reports.add(kind, point);
  final result = await findDetour(
    router,
    from: me,
    to: destination,
    mode: route.mode,
    avoid: reports.blockedPoints,
    heading: heading,
  );
  switch (result.status) {
    case DetourStatus.failed:
      return BlockOutcome.failed;
    case DetourStatus.none:
      return BlockOutcome.noDetour;
    case DetourStatus.found:
      if (!stillValid()) return BlockOutcome.notNavigating;
      apply(result.route!);
      return BlockOutcome.rerouted;
  }
}

/// What the strip under the banner tells after a closure or a jam was
/// reported; [reportId] is the report that "Rückgängig" lifts again.
class BlockNotice {
  final BlockOutcome outcome;
  final ReportKind kind;
  final String? reportId;

  const BlockNotice(this.outcome, this.kind, {this.reportId});
}
