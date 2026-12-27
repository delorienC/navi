import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/routing_service.dart';
import '../services/exit_service.dart';
import 'detour.dart';
import 'exit_detour.dart';
import 'road_report.dart';
import 'road_reports.dart';

/// What came of a closure or jam the driver reported.
enum BlockOutcome {
  /// A new route that avoids it is in use.
  rerouted,

  /// The report is drawn, but every route the server knows passes it.
  noDetour,

  /// A new route over the next motorway exit is in use.
  exitDetour,

  /// On a motorway, but no exit ahead: the old route stays.
  noExit,

  /// The routing server could not be asked; the old route stays.
  failed,

  /// The destination is closer than the point would be: nothing to avoid.
  tooClose,

  /// There is no navigation.
  notNavigating,

  /// Calculated anew after leaving the route: it still leads past the point.
  noWayRound,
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
  ExitService? exits,
  void Function(ExitDetour detour)? onExit,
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
      if (exits == null || !onMotorway(route, along + reportAhead)) return BlockOutcome.noDetour;
      final viaExit = await findExitDetour(
        router: router,
        exits: exits,
        route: route,
        along: along,
        me: me,
        destination: destination,
        heading: heading,
      );
      if (!stillValid()) return BlockOutcome.notNavigating;
      switch (viaExit.status) {
        case ExitStatus.found:
          onExit?.call(viaExit);
          apply(viaExit.route!);
          return BlockOutcome.exitDetour;
        case ExitStatus.noExit:
          return BlockOutcome.noExit;
        case ExitStatus.noRoute:
          return BlockOutcome.noDetour;
        case ExitStatus.failed:
          return BlockOutcome.failed;
      }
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

  /// For [BlockOutcome.exitDetour]: the exit and the way to it in metres.
  final Junction? exit;
  final double? exitDistance;

  /// For a jam with an accident: the text of the strip, and what "Rückgängig"
  /// does. The strip then shows the accident sign.
  final String? accidentText;
  final Future<void> Function()? undo;

  bool get accident => accidentText != null;

  const BlockNotice(this.outcome, this.kind,
      {this.reportId, this.exit, this.exitDistance, this.accidentText, this.undo});
}

/// News about a jam on the route.
enum JamNews { ahead, gone, free, detour, stays }

/// The strip for [JamNews]: a title, a line below and, for a detour taken,
/// what "Rückgängig" does.
class JamNotice extends BlockNotice {
  final JamNews news;
  final String title;
  final String detail;

  const JamNotice(this.news, this.title, this.detail, {super.undo})
      : super(news == JamNews.detour ? BlockOutcome.rerouted : BlockOutcome.noDetour, ReportKind.jam);
}
