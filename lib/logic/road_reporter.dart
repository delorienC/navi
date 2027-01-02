import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/exit_service.dart';
import '../services/geo_math.dart';
import '../services/navigation_engine.dart';
import '../services/routing_service.dart';
import '../services/storage_service.dart';
import 'accident_avoider.dart';
import 'block_report.dart';
import '../texts.dart';
import '../texts_local_route.dart';
import 'detour.dart';
import 'exit_detour.dart';
import 'jam_watch.dart';
import 'road_report.dart';
import 'road_reports.dart';
import 'route_claim.dart';
import 'works_ahead.dart';
import 'works_line.dart';

/// What the reporter needs to know of the navigation, and how it hands over a
/// new route.
abstract class ReporterHost {
  NavigationEngine? get engine;
  LatLng? get me;
  LatLng? get destination;
  double? get heading;
  double get along;

  /// The limit in km/h that the driver or the camera set and that holds now.
  int? get ownLimit;
  bool get disposed;

  /// The navigation goes on along [route].
  void adopt(RouteResult route);
}

/// The driver's reports during a navigation (roadworks, closure, jam), the
/// detours they cause and the notice the strip under the banner shows.
class RoadReporter {
  final RoutingService _router;
  final ReporterHost _host;
  final void Function() _onChange;
  final ExitService? _exits;
  final void Function(String text)? _say;
  late final RoadReports reports;

  /// Roadworks announced ahead ("Baustelle 2 Kilometer voraus").
  late final WorksAhead works;

  /// Takes a jam with an accident ahead and goes around it.
  late final AccidentAvoider accidents;

  /// Tells of jams ahead, goes round them and notices when they are gone.
  late final JamWatch jams;

  /// Shown after a closure or a jam; null when there is nothing to tell.
  BlockNotice? notice;

  RoadReporter({
    required RoutingService routing,
    required StorageService storage,
    required DateTime Function() now,
    required void Function() onChange,
    required ReporterHost navigation,
    void Function(String id)? onRemoved,
    ExitService? exits,
    void Function(String text)? say,
  }) : _router = routing,
       _exits = exits, // ignore: prefer_initializing_formals
       _say = say, // ignore: prefer_initializing_formals
       _host = navigation,
       _onChange = onChange {
    reports = RoadReports(storage: storage, now: now, onChange: onChange, onRemoved: onRemoved);
    works = WorksAhead(reports, onChange, () => _host.ownLimit);
    // Those nobody confirmed for long may be gone.
    routing.delay = (route) => worksDelay(reports.all.where((r) => !reports.isStale(r)), route);
    accidents = AccidentAvoider(routing, navigation, (t) => say?.call(t), (n) {
      notice = n;
      onChange();
    }, exits: exits);
    jams = JamWatch(routing, exits, navigation, now, (t) => say?.call(t), (n) {
      if (notice?.undo != null && n.undo == null) return; // "Rückgängig" stays in reach
      notice = n;
      onChange();
    });
  }

  /// The navigation ended.
  void resetTraffic() {
    accidents.reset();
    jams.reset();
  }

  void dismissNotice() {
    if (notice == null) return;
    notice = null;
    _onChange();
  }

  /// The driver reports a closure or a jam ahead; a new route avoids it.
  Future<BlockOutcome> reportBlock(ReportKind kind) async {
    ExitDetour? viaExit;
    final outcome = await reportBlockedRoad(
      kind: kind,
      reports: reports,
      router: _router,
      host: _host,
      exits: _exits,
      onExit: (d) => viaExit = d,
    );
    final shown = outcome == BlockOutcome.tooClose || outcome == BlockOutcome.notNavigating
        ? null
        : reports.ofKind(kind)?.id;
    notice = BlockNotice(outcome, kind, reportId: shown, exit: viaExit?.exit, exitDistance: viaExit?.exitDistance);
    final closure = kind == ReportKind.closure;
    if (outcome == BlockOutcome.exitDetour) _say?.call(Texts.detourExitAnnouncement(closure: closure));
    if (outcome == BlockOutcome.noExit) _say?.call(Texts.detourExitNoneAnnouncement);
    _onChange();
    return outcome;
  }

  /// A new route after leaving the old one: if it still leads past a reported
  /// closure or jam, the driver is told, and true comes back.
  bool tellIfBlocked(RouteResult route) {
    for (final r in reports.all.reversed) {
      if (!r.blocks || !passesNear(route, r.position)) continue;
      notice = BlockNotice(BlockOutcome.noWayRound, r.kind);
      _say?.call(LocalRouteTexts.noWayRoundSpoken);
      _onChange();
      return true;
    }
    return false;
  }

  /// "Rückgängig": the report goes and the route is asked for again with the
  /// reports that are left. Asked once more if the route or the destination
  /// changed before the answer came.
  Future<void> undo(String id) async {
    notice = null;
    reports.remove(id);
    for (var tries = 0; tries < 2; tries++) {
      final claim = RouteClaim(_host), route = claim.route, dest = claim.destination, me = _host.me;
      if (_host.disposed || route == null || dest == null || me == null) break;
      final result = await findDetour(
        _router,
        from: me,
        to: dest,
        mode: route.mode,
        avoid: reports.blockedPoints,
        heading: _host.heading,
      );
      if (!claim.holds) continue;
      if (result.route case final found?) _host.adopt(found);
      break;
    }
    _onChange();
  }

  /// Closures and jams on the route that lie behind the car are forgotten.
  void dropPassed(RouteResult route, double along) {
    jams.moved();
    if (reports.blockedPoints.isEmpty) return;
    reports.dropPassed((p) {
      final at = projectOnLine(p, route.points, route.cumulative);
      return at.offset < detourClearance && at.along < along - 100;
    });
  }
}
