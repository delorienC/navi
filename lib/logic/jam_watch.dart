import 'dart:async';
import 'dart:math' as math;

import '../models.dart';
import '../services/exit_service.dart';
import '../services/routing_service.dart';
import '../services/traffic_events.dart';
import '../texts_jam.dart';
import '../traffic_models.dart';
import 'accident_avoider.dart';
import 'accident_jam.dart';
import 'block_report.dart';
import 'detour.dart';
import 'jam_detour.dart';
import 'road_reporter.dart';
import 'route_claim.dart';
import 'traffic_watch.dart';

/// A jam farther away than this (m) has no strip yet: it is told in a notice.
const jamStripWithin = 20000.0;

/// It is decided this far (m) before the detour leaves the route, so there is
/// time to change lanes; without a detour this far before the jam.
const jamDecideBefore = 3000.0;

/// A detour must save at least this much.
const jamMinSaving = Duration(minutes: 2);

/// Faster than this through half of the jam (at least [jamFreeMetres]): there
/// is none any more.
const jamFreeKmh = 70.0;
const jamFreeMetres = 500.0;

/// What is known of one jam ahead.
class _Jam {
  RouteTrafficEvent report;
  DateTime seenAt;

  /// A route round it, found early; [extra] seconds longer without the jam.
  RouteResult? detour;
  double extra = 0;
  double? decideAt;
  bool searched = false, decided = false;

  /// When and where the car drove into it.
  ({DateTime time, double along})? entered;

  _Jam(this.report, this.seenAt);
}

/// Follows the jams ahead on the route: tells how long each one is, looks for
/// a way round it early, takes that way shortly before the turn only if the
/// jam is still there and it saves time, and says when a jam is gone.
///
/// A jam with an accident gets its detour from the [AccidentAvoider]; here it
/// is only told that it is gone.
class JamWatch {
  final RoutingService _router;
  final ExitService? _exits;
  final ReporterHost _host;
  final DateTime Function() _now;
  final void Function(String text) _say;
  final void Function(BlockNotice notice) _notify;

  final _jams = <String, _Jam>{};
  final _told = <TrafficEvent>[]; // also after a new route, not twice
  final _dealt = <TrafficEvent>[]; // decided, "Rückgängig" does not ask again
  RouteResult? _route;
  TrafficWatch? _traffic;
  bool _searching = false;
  int _drive = 0;

  JamWatch(this._router, this._exits, this._host, this._now, this._say, this._notify);

  static bool _in(List<TrafficEvent> list, TrafficEvent e) => list.any((t) => sameReport(t, e));

  /// New reports came in.
  void check(TrafficWatch traffic) {
    _traffic = traffic;
    final route = _host.engine?.route;
    if (route == null || traffic.reportRoute != route) return;
    if (route != _route) {
      _route = route; // another route: what is not on it is not "gone"
      _jams.clear();
    }
    final along = _host.along;
    final ahead = traffic.ahead(along, withDismissed: true);
    final accidents = {
      for (final a in accidentJams(ahead)) ...[a.accident.event.id, if (a.jam != null) a.jam!.event.id],
    };
    final now = {
      for (final e in ahead)
        if (e.event.kind == TrafficKind.jam) e.event.id: e,
    };
    _dropGone(traffic, now, along);
    for (final e in now.values) {
      final at = traffic.report.warningsAt[e.event.road];
      if (at == null) continue;
      (_jams[e.event.id] ??= _Jam(e, at))
        ..report = e
        ..seenAt = at;
    }
    _tell(accidents, along);
    unawaited(_search(accidents, traffic));
  }

  /// A jam is gone if newer data of its motorway no longer name it.
  void _dropGone(TrafficWatch traffic, Map<String, RouteTrafficEvent> now, double along) {
    final missing = [
      for (final id in _jams.keys)
        if (!now.containsKey(id)) id,
    ];
    for (final id in missing) {
      final jam = _jams.remove(id)!;
      final at = traffic.report.warningsAt[jam.report.event.road];
      if (jam.report.alongEnd <= along || at == null || !at.isAfter(jam.seenAt)) continue;
      if (traffic.isHidden(id)) continue;
      // An event that stays on the list as an accident is no free road.
      if (traffic.report.events.any((e) => e.event.id == id)) continue;
      if (!_in(_told, jam.report.event)) continue;
      _forget(jam.report.event);
      _say(JamTexts.goneSpoken);
      _notify(JamNotice(JamNews.gone, JamTexts.goneTitle, JamTexts.goneDetail(jam.report.event.road)));
    }
  }

  void _forget(TrafficEvent e) {
    _told.removeWhere((t) => sameReport(t, e));
    _dealt.removeWhere((t) => sameReport(t, e));
  }

  /// Tells one jam at a time, the one that costs most first.
  void _tell(Set<String> accidents, double along) {
    final fresh = [
      for (final j in _jams.values)
        if (!_in(_told, j.report.event)) j.report,
    ]..sort((a, b) => _cost(b).compareTo(_cost(a)));
    for (final e in fresh) {
      final ahead = e.alongStart - along;
      // The avoider speaks of a near accident; in the jam itself it is known.
      if (ahead <= 0 || accidents.contains(e.event.id) && ahead <= accidentLookAhead) {
        _told.add(e.event);
        continue;
      }
      _told.add(e.event);
      _say(JamTexts.speak(e.event.road, ahead, e.length, e.event.delayMinutes));
      if (ahead > jamStripWithin) {
        _notify(
          JamNotice(
            JamNews.ahead,
            JamTexts.title(e.length),
            JamTexts.detail(e.event.road, ahead, e.event.delayMinutes),
          ),
        );
      }
      return;
    }
  }

  /// Seconds the jam costs; without a number it is taken as driven at 20 km/h
  /// instead of 100.
  static double _cost(RouteTrafficEvent e) =>
      e.event.delayMinutes != null ? e.event.delayMinutes! * 60.0 : e.length / 1000 * 144;

  Future<void> _search(Set<String> accidents, TrafficWatch traffic) async {
    if (_searching) return;
    final engine = _host.engine, me = _host.me, dest = _host.destination, route = _route;
    if (engine == null || me == null || dest == null || route == null) return;
    final claim = RouteClaim(_host);
    final along = _host.along, drive = _drive;
    final jam = _jams.values
        .where(
          (j) =>
              !j.searched &&
              !_in(_dealt, j.report.event) &&
              !accidents.contains(j.report.event.id) &&
              traffic.oldSince(j.report) == null &&
              j.report.alongStart - along > detourClearance &&
              _cost(j.report) >= jamMinSaving.inSeconds,
        )
        .firstOrNull;
    if (jam == null) return;
    _searching = true;
    final e = jam.report;
    final DetourResult result;
    try {
      result = await findJamDetour(
        router: _router,
        exits: _exits,
        route: route,
        along: along,
        me: me,
        destination: dest,
        jamStart: e.alongStart,
        jamEnd: e.alongEnd,
        avoid: jamPoints(route, e.alongStart, e.alongEnd),
        heading: _host.heading,
      );
    } finally {
      _searching = false;
    }
    if (drive != _drive || !claim.holds || claim.route != route) return;
    if (result.status == DetourStatus.failed) return; // again with the next data
    jam.searched = true;
    jam.decideAt = e.alongStart - jamDecideBefore;
    final detour = result.route;
    if (detour != null) {
      jam.detour = detour;
      jam.extra = detour.duration - route.duration * (1 - along / route.lineLength);
      jam.decideAt = leavesAt(route, detour, along, e.alongStart) - jamDecideBefore;
    }
    moved();
    unawaited(_search(accidents, traffic)); // the next jam, if there is one
  }

  /// The car moved: decides about a detour, and notices a jam that is none.
  void moved() {
    final traffic = _traffic, route = _route;
    if (traffic == null || route == null || _host.engine?.route != route) return;
    final along = _host.along;
    for (final jam in _jams.values.toList()) {
      if (_isFree(jam, along)) {
        _jams.remove(jam.report.event.id);
        _forget(jam.report.event);
        traffic.hide(jam.report.event.id);
        _say(JamTexts.freeSpoken);
        _notify(const JamNotice(JamNews.free, JamTexts.freeTitle, JamTexts.freeDetail));
        continue;
      }
      final at = jam.decideAt;
      if (jam.decided || at == null || along < at || along >= jam.report.alongStart) continue;
      if (traffic.oldSince(jam.report) != null) continue; // too old to act on
      jam.decided = true;
      _dealt.add(jam.report.event);
      if (_decide(jam, route)) return;
    }
  }

  bool _isFree(_Jam jam, double along) {
    final e = jam.report;
    if (along < e.alongStart || along >= e.alongEnd) return false;
    final start = jam.entered ??= (time: _now(), along: along);
    final driven = along - start.along;
    if (driven < math.max(jamFreeMetres, e.length / 2)) return false;
    final seconds = _now().difference(start.time).inMilliseconds / 1000;
    return seconds > 0 && driven / seconds * 3.6 >= jamFreeKmh;
  }

  /// True if the detour is taken.
  bool _decide(_Jam jam, RouteResult old) {
    final e = jam.report, detour = jam.detour, me = _host.me;
    final saved = _cost(e) - jam.extra;
    if (detour == null || me == null || saved < jamMinSaving.inSeconds || !passesNear(detour, me)) {
      _say(JamTexts.staysSpoken);
      _notify(const JamNotice(JamNews.stays, JamTexts.staysTitle, JamTexts.staysDetail));
      return false;
    }
    final minutes = (saved / 60).round();
    final claim = RouteClaim(_host);
    _host.adopt(detour);
    _say(JamTexts.detourSpoken(minutes));
    _notify(
      JamNotice(
        JamNews.detour,
        JamTexts.detourTitle(minutes),
        JamTexts.detourDetail(e.event.road),
        undo: () async {
          if (claim.sameGoal) _host.adopt(old); // to another destination it is no way back
        },
      ),
    );
    return true;
  }

  /// The navigation ended.
  void reset() {
    _drive++;
    _jams.clear();
    _told.clear();
    _dealt.clear();
    _route = null;
    _traffic = null;
  }
}
