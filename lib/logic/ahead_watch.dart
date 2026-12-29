// ignore_for_file: prefer_initializing_formals
import 'package:flutter/foundation.dart';

import '../models.dart';
import 'ahead_plans.dart';
import 'ahead_scan.dart';
import 'ahead_tracker.dart';
import 'caution_watch.dart';
import 'game/road_sign.dart';
import 'hazard_watch.dart';
import 'listed_limit.dart';
import 'echo_guard.dart';
import 'navi_controller.dart';
import 'voice_level.dart';
import 'road_reports.dart';
import 'speed_watch.dart';
import 'traffic_watch.dart';

/// The hint "ahead": looks for limits, roadworks, closures and jams on the
/// route, shows the limits in a strip and says every place once. What it says
/// is noted in the [EchoGuard] so the microphone never hears it as a command.
class AheadWatch {
  final AheadScan _scan = AheadScan();
  final AheadTracker _tracker = AheadTracker();
  final _hazards = HazardWatch();

  /// The hint to be especially careful.
  final caution = CautionWatch();
  bool _spoke = false;
  final EchoGuard echo;
  final void Function(String text) _say;
  final VoiceLevel Function() _level;
  final bool Function() _busy;

  List<AheadHint> _hints = const [];

  AheadWatch({
    required this.echo,
    required void Function(String text) say,
    required VoiceLevel Function() level,
    required bool Function() busy,
  }) : _say = say,
       _level = level,
       _busy = busy;

  /// The limit ahead for the list of signs, whatever the sound level, or null.
  ListedLimit? get listed => _listed;
  ListedLimit? _listed;

  /// Hints that are on now, nearest first.
  List<AheadHint> get hints => _hints;

  /// The nearest hint for a limit (shown as a strip), or null.
  AheadHint? get limitHint {
    for (final h in _hints) {
      if (h.spot.kind == AheadKind.limit || h.spot.kind == AheadKind.limitEnds) return h;
    }
    return null;
  }

  /// The nearest hint "Einmündung voraus", or null.
  AheadHint? get junctionHint {
    for (final h in _hints) {
      if (h.spot.kind == AheadKind.junction) return h;
    }
    return null;
  }

  /// Roadworks, closures and jams the driver reported, ahead within the step.
  List<AheadHint> get ownHints => [
    for (final h in _hints)
      if (h.spot.own &&
          (h.spot.kind == AheadKind.roadworks || h.spot.kind == AheadKind.closure || h.spot.kind == AheadKind.jam))
        h,
  ];

  void reset() {
    _tracker.reset();
    _hazards.reset();
    caution.reset();
    _hints = const [];
    _listed = null;
  }

  /// "limit ahead" (strip and voice) only at sound "on", or at
  /// every level when the car is far too fast for it. The other hints are
  /// always shown.
  bool _visible(AheadSpot spot, double speedKmh) => switch (spot.kind) {
    AheadKind.limit => _level().saysAll || farTooFast(kmh: speedKmh, limit: spot.kmh!),
    AheadKind.limitEnds => _level().saysAll,
    _ => true,
  };

  /// May the spot be said at the sound level now? A limit only when the car is
  /// faster than it allows: at "on" as soon as it is, at "only
  /// warnings" when it is far too fast, at "off" never. The end of a limit only at "on"; roadworks, closures and jams at
  /// "on" and "only warnings".
  @visibleForTesting
  bool mayDo(AheadSpot spot, double speedMs) {
    final level = _level();
    return switch (spot.kind) {
      AheadKind.limit =>
        level.saysAll
            ? isOverLimit(kmh: speedMs * 3.6, limit: spot.kmh!, wasOver: false)
            : level.saysWarnings && farTooFast(kmh: speedMs * 3.6, limit: spot.kmh!),
      AheadKind.limitEnds => level.saysAll,
      AheadKind.jamAccident => false, // the detour says it, no second announcement
      _ => level.saysWarnings,
    };
  }

  /// One fix of [c] on its route.
  void feed(NaviController c) {
    final e = c.engine;
    if (e == null) return;
    _spoke = false;
    update(
      route: e.route,
      along: c.along,
      speedMs: c.speed,
      limits: c.limits,
      reports: c.reports,
      traffic: c.traffic,
      signs: c.game.signs,
    );
    _sayHazard(c);
  }

  /// A remembered danger sign ahead, after the other hints.
  void _sayHazard(NaviController c) {
    if (!_level().saysWarnings) return;
    final text = _hazards.feed(c, busy: _spoke || _busy());
    if (text != null) warn(text);
  }

  /// A place with many accidents ahead: shown at every sound level, said last.
  /// After [NaviController.way] has seen the fix, so the distance is that of now.
  void feedCaution(NaviController c) {
    if (c.nav?.arrived ?? false) return;
    final mute = !_level().saysWarnings;
    final text = caution.feed(c, busy: !mute && (_spoke || _busy()));
    if (text != null && !mute) warn(text);
  }

  /// One fix on the route.
  void update({
    required RouteResult route,
    required double along,
    required double speedMs,
    required SpeedWatch limits,
    required RoadReports reports,
    required TrafficWatch traffic,
    List<RoadSign> signs = const [],
  }) {
    final current = limits.shownLimit;
    final now = limits.clock;
    // A limit outside its hours is no hint and holds no stretch of the map.
    final held = [
      for (final r in limits.remembered)
        if (r.holdsAt(now)) r,
    ];
    final horizon = AheadTracker.tiers.last + AheadScan.step;
    final routeLimits = limits.routeLimits;
    final mapSpots = routeLimits == null
        ? const <AheadSpot>[]
        : _scan.mapLimits(limits: routeLimits, route: route, along: along, horizon: horizon, current: current);
    final own = [
      ..._scan.remembered(held, along, current),
      ..._scan.townGates(limits.townGates, route, along, current, inTown: limits.inTown),
      if (limits.openRoad) ..._scan.junctions(signs, route, along),
    ];
    _listed = nextListedLimit(
      spots: [
        if (routeLimits != null)
          ..._scan.mapLimits(
            limits: routeLimits,
            route: route,
            along: along,
            horizon: 700,
            current: current,
            higher: true,
          ),
        ..._scan.remembered(held, along, current, higher: true),
        ..._scan.townGates(limits.townGates, route, along, current, inTown: limits.inTown, higher: true),
      ],
      base: along,
      plans: limits.plans.all,
      speedMs: speedMs,
      current: current,
      least: limits.inTown ? AheadPlans.showFromInTown : AheadPlans.showFrom,
    );
    final speedKmh = speedMs * 3.6;
    final spots = [
      for (final m in [
        for (final m in mapSpots)
          // The driver's word counts more than the map on a stretch he set.
          if (!held.any((r) => r.contains(m.along)) &&
              !own.any((o) => o.kind == m.kind && o.kmh == m.kmh && (o.along - m.along).abs() < 60))
            m,
        ...own,
      ])
        if (_visible(m, speedKmh)) m,
      ..._scan.reports(reports.all, route, along),
      ..._scan.traffic(traffic.ahead(along), along),
    ];
    final u = _tracker.update(
      along: along,
      speedMs: speedMs,
      spots: spots,
      speak: (spot) => mayDo(spot, speedMs),
      busy: _busy(),
    );
    _hints = u.shown;
    caution.noteLimits(u.shown, speedMs, limits.clock);
    final say = u.say;
    if (say != null) warn(caution.spoken(say));
  }

  /// One fix in a free drive: only what lies reliably ahead (limits of the
  /// driver and town borders), with the same rules as on a route.
  void feedFree(NaviController c) {
    final pos = c.me;
    if (pos == null) return;
    _spoke = false;
    _listed = nextListedLimit(
      spots: c.limits.freeAhead(pos, c.speed > 1 ? c.heading : null, horizon: 700, higher: true),
      base: 0,
      plans: c.limits.plans.all,
      speedMs: c.speed,
      current: c.limits.shownLimit,
      least: c.limits.inTown ? AheadPlans.showFromInTown : AheadPlans.showFrom,
    );
    final speedKmh = c.speed * 3.6;
    final spots = [
      for (final s in c.limits.freeAhead(pos, c.speed > 1 ? c.heading : null, signs: c.game.signs))
        if (_visible(s, speedKmh)) s,
    ];
    final u = _tracker.update(
      along: 0, // the distance of a spot is its along
      speedMs: c.speed,
      spots: spots,
      speak: (spot) => mayDo(spot, c.speed),
      busy: _busy(),
    );
    _hints = u.shown;
    caution.noteLimits(u.shown, c.speed, c.limits.clock);
    final say = u.say;
    if (say != null) warn(caution.spoken(say));
    _sayHazard(c);
  }

  /// Says a warning of any part of the app.
  void warn(String text) {
    _spoke = true;
    _say(text);
  }
}
