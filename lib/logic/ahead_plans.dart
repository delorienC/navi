import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'game/sign_kind.dart';
import 'time_window.dart';
import 'turn_detector.dart';

/// What the driver announced ahead: "Tempo 70 in 300 Meter".
enum PlanKind { limit, liftLimit, town, townEnd, signs }

/// One announcement: [meters] ahead of the place where it was said. It holds
/// from the sign on, never before. [left] counts down as the car drives.
class AheadPlan {
  final int id;
  final PlanKind kind;
  final int? kmh;
  final TimeWindow? window;
  final List<SignKind> signs;
  final int meters;
  final bool onRoute;

  /// The camera has read it, see SeenLimit.
  final bool seen;
  double driven;

  /// What was said, where the driver began to speak and when: if the
  /// announcement is lost on the way, this goes to the trip log.
  final String heard;
  final LatLng? said;
  final double? saidBearing;
  final DateTime? when;

  AheadPlan(
    this.id,
    this.kind,
    this.meters,
    this.driven, {
    this.kmh,
    this.window,
    this.signs = const [],
    this.onRoute = false,
    this.seen = false,
    this.heard = '',
    this.said,
    this.saidBearing,
    this.when,
  });

  /// Metres still to drive to the sign.
  double get left => meters - driven;
}

/// The announcements that wait for the car, in the order of their distance.
/// Without a route a turn drops them: the road they were said for is left.
class AheadPlans extends ChangeNotifier {
  /// The list shows a limit at least this far before it (m), like other signs.
  static const showFrom = 500.0;
  static const showFromInTown = 300.0;

  /// Slower than this the car stands (m/s).
  static const minSpeedMs = 1.0;
  static const _brake = 1.5; // m/s2 coasting and braking
  static const _reaction = 4.0; // s

  final _plans = <AheadPlan>[];
  final _turns = TurnDetector();
  int _next = 0;
  LatLng? _last;

  /// Told when an announcement is lost: a turn left its road, or the trip ended.
  void Function(AheadPlan plan)? onLost;

  /// Told when the car has reached [plan]; the input is made there.
  void Function(AheadPlan plan, LatLng at, double? heading)? onArrive;

  List<AheadPlan> get all => List.unmodifiable(_plans);
  bool get isEmpty => _plans.isEmpty;
  bool get isNotEmpty => _plans.isNotEmpty;

  /// Limits (and town signs) ahead, nearest first.
  List<AheadPlan> get limits => [
    for (final p in _plans)
      if (p.kind != PlanKind.signs) p,
  ]..sort((a, b) => a.left.compareTo(b.left));

  /// How far before a sign at [targetKmh] it shows in the list when the car
  /// drives [speedMs]: far enough to coast and brake to it, at least 500 m.
  static double leadMeters(double speedMs, int targetKmh, {double least = showFrom}) =>
      math.max(least, brakeMeters(speedMs, targetKmh));

  /// The way to coast and brake from [speedMs] down to [targetKmh], with the
  /// time to react; 0 if the car is not faster.
  static double brakeMeters(double speedMs, int targetKmh) {
    final to = targetKmh / 3.6;
    if (speedMs <= to) return 0;
    return (speedMs * speedMs - to * to) / (2 * _brake) + speedMs * _reaction;
  }

  /// The limits that show in the list now.
  List<AheadPlan> visibleLimits(double speedMs) => [
    for (final p in limits)
      if (p.left > 0 && p.left <= leadMeters(speedMs, p.kmh ?? 130)) p,
  ];

  AheadPlan add(
    PlanKind kind,
    int meters, {
    double driven = 0,
    int? kmh,
    TimeWindow? window,
    List<SignKind> signs = const [],
    bool onRoute = false,
    bool seen = false,
    LatLng? at,
    String heard = '',
    LatLng? said,
    double? saidBearing,
    DateTime? when,
  }) {
    final plan = AheadPlan(
      _next++,
      kind,
      meters,
      driven,
      kmh: kmh,
      window: window,
      signs: signs,
      onRoute: onRoute,
      seen: seen,
      heard: heard,
      said: said,
      saidBearing: saidBearing,
      when: when,
    );
    if (!onRoute && !_plans.any((p) => !p.onRoute)) {
      _turns.reset();
      _turns.markStart();
    }
    if (_plans.isEmpty) _last = at; // the first step after saying counts, too
    _plans.add(plan);
    notifyListeners();
    return plan;
  }

  void remove(int id) {
    final before = _plans.length;
    _plans.removeWhere((p) => p.id == id);
    if (_plans.length != before) notifyListeners();
  }

  void clear() {
    if (_plans.isEmpty) return;
    _plans.clear();
    notifyListeners();
  }

  void _lose(AheadPlan p) => onLost?.call(p);

  /// The trip ended: what did not come to its place is lost.
  void endTrip() {
    if (_plans.isEmpty) return;
    final gone = [..._plans];
    _plans.clear();
    gone.forEach(_lose);
    notifyListeners();
  }

  /// One fix: counts down, hands over what the car has reached, drops what a
  /// turn leaves behind.
  void feed(LatLng pos, double speedMs, double? heading, {int? wayId}) {
    if (_plans.isEmpty) return;
    final last = _last;
    _last = pos;
    final step = last == null ? 0.0 : const Distance()(last, pos);
    // At a standstill the GPS jitter is no way driven (as in SignRuns).
    if (step < 250 && speedMs >= minSpeedMs) {
      for (final p in _plans) {
        p.driven += step;
      }
    }
    if (_plans.any((p) => !p.onRoute) && _turns.update(pos, speedMs, wayId: wayId)) {
      final gone = [
        for (final p in _plans)
          if (!p.onRoute) p,
      ];
      _plans.removeWhere(gone.contains);
      gone.forEach(_lose);
    }
    final arrived = [
      for (final p in _plans)
        if (p.left <= 0) p,
    ];
    _plans.removeWhere(arrived.contains);
    for (final p in arrived) {
      onArrive?.call(p, pos, heading);
    }
    notifyListeners();
  }
}
