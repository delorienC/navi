import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/routing_service.dart';
import '../texts_accident.dart';
import '../traffic_models.dart';
import 'accident_jam.dart';
import 'block_report.dart';
import '../services/exit_service.dart';
import 'detour.dart';
import 'jam_detour.dart';
import 'road_report.dart';
import 'road_reporter.dart';
import 'route_claim.dart';

/// A jam with an accident is looked at when it is this close ahead (m).
const accidentLookAhead = 30000.0;

/// Takes a jam with an accident that lies ahead on the route and asks the
/// routing server for a route around it, once per accident. A new route is
/// only taken if it keeps clear of the whole jam; else the old one stays and
/// that is said. After "Rückgängig" the accident is not tried again.
class AccidentAvoider {
  final RoutingService _router;
  final ReporterHost _host;
  final void Function(String text) _say;
  final void Function(BlockNotice? notice) _notify;
  final ExitService? _exits;
  final _done = <String>{}; // dealt with: found, none, or tried [maxFailures] times
  final _failures = <String, int>{};
  final _said = <String>{}; // "searching" and "offline" are said once per accident

  /// A network failure does not count as the try; it is repeated this often.
  static const maxFailures = 3;

  AccidentAvoider(this._router, this._host, this._say, this._notify, {ExitService? exits})
    : _exits = exits; // ignore: prefer_initializing_formals

  /// The accidents with a jam ahead of [along] on the current route.
  List<AccidentJam> ahead(List<RouteTrafficEvent> events, double along) => [
    for (final a in accidentJams(events))
      if (a.hasJam && a.alongEnd > along && a.alongStart - along <= accidentLookAhead) a,
  ];

  /// Deals with the first accident not tried yet; returns true if it tried.
  /// One question at a time: new data may come in while the servers think.
  Future<bool> check(List<RouteTrafficEvent> events) async {
    if (_asking) return false;
    _asking = true;
    try {
      return await _check(events);
    } finally {
      _asking = false;
    }
  }

  bool _asking = false;

  Future<bool> _check(List<RouteTrafficEvent> events) async {
    final engine = _host.engine, dest = _host.destination, me = _host.me;
    if (engine == null || dest == null || me == null) return false;
    final along = _host.along;
    for (final a in ahead(events, along)) {
      if (_done.contains(a.key)) continue;
      await _avoid(a, engine.route, along, dest, me);
      return true;
    }
    return false;
  }

  Future<void> _avoid(AccidentJam a, RouteResult old, double along, LatLng dest, LatLng me) async {
    final claim = RouteClaim(_host);
    if (along >= a.alongStart - detourClearance) {
      _done.add(a.key);
      _finish(BlockOutcome.noDetour, AccidentTexts.noticeNone, AccidentTexts.speakNone);
      return;
    }
    if (_said.add('${a.key}/search')) _say(AccidentTexts.speakSearching);
    final avoid = avoidPoints(a, old);
    final result = await findJamDetour(
      router: _router,
      exits: _exits,
      route: old,
      along: along,
      me: me,
      destination: dest,
      jamStart: a.alongStart,
      jamEnd: a.alongEnd,
      avoid: avoid,
      heading: _host.heading,
    );
    if (!claim.holds) return; // looked at again with the next data
    final route = result.route;
    switch (result.status) {
      case DetourStatus.found:
        _done.add(a.key);
        _host.adopt(route!);
        _finish(
          BlockOutcome.rerouted,
          AccidentTexts.noticeFound,
          AccidentTexts.speakFound,
          undo: () => _undo(old, claim),
        );
      case DetourStatus.none:
        _done.add(a.key);
        _finish(BlockOutcome.noDetour, AccidentTexts.noticeNone, AccidentTexts.speakNone);
      case DetourStatus.failed:
        if ((_failures[a.key] = (_failures[a.key] ?? 0) + 1) >= maxFailures) _done.add(a.key);
        if (_said.add('${a.key}/offline')) {
          _finish(BlockOutcome.failed, AccidentTexts.noticeOffline, AccidentTexts.speakOffline);
        }
    }
  }

  /// The points a detour has to keep clear of: along the jam and at the
  /// accident itself.
  List<LatLng> avoidPoints(AccidentJam a, RouteResult route) => [
    ...jamPoints(route, a.alongStart, a.alongEnd),
    a.accident.event.position,
  ];

  void _finish(BlockOutcome outcome, String text, String spoken, {Future<void> Function()? undo}) {
    _say(spoken);
    _notify(BlockNotice(outcome, ReportKind.jam, accidentText: text, undo: undo));
  }

  /// [old] leads to the destination of [claim]: to another one it is no way back.
  Future<void> _undo(RouteResult old, RouteClaim claim) async {
    if (!claim.sameGoal) return _notify(null);
    _notify(const BlockNotice(BlockOutcome.rerouted, ReportKind.jam, accidentText: AccidentTexts.noticeUndone));
    _host.adopt(old);
    _say(AccidentTexts.speakUndone);
  }

  /// A new navigation: the accidents may be tried again.
  void reset() {
    _done.clear();
    _failures.clear();
    _said.clear();
  }
}
