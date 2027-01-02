part of 'sign_game.dart';

/// What the list shows on the drive, beyond the places that are saved.
extension SignGameDrive on SignGame {
  /// The signs the camera reads now, before they are put in: the driver shall see them
  /// before the junction, not behind it.
  set inSight(List<SignKind> kinds) {
    if (listEquals([for (final s in _inSight) s.kind], kinds)) return;
    _inSight = [for (final k in kinds) RoadSign(id: -1 - k.index, kind: k, at: const LatLng(0, 0))];
    _changed();
  }

  /// The plate below the sign of [kind] at [at] says that what it tells of is [meters] ahead.
  void begins(SignKind kind, LatLng at, double? bearing, int meters) {
    final sign = _signs.where((s) => s.kind == kind && s.isAt(at, bearing, within: SignGame.sameWithin)).lastOrNull;
    if (sign == null) return;
    _runs.start(sign, begins: meters);
    _changed();
  }

  /// One fix of [c]: counts down the signs with a length.
  void drive(NaviController c) {
    final pos = c.me;
    _speed = c.speed;
    if (!shows || pos == null) return;
    _runs.junctionAfter = (at) => c.way.junctionAfter(at, c.limits.routeLimits?.ways ?? const []);
    _runs.elsewhere = (s) => c.way.onSlipRoad(s.at, s.bearing);
    _runs.drive(
      _signs,
      pos,
      c.heading,
      speedMs: c.speed,
      route: c.engine?.route,
      along: c.along,
      offRoute: c.nav?.offRoute ?? false,
      wayId: c.limits.wayId(pos, c.heading),
      inTown: c.limits.inTown,
    );
    final awaited = _runs.awaits;
    if (awaited.isEmpty) return;
    final provided = c.way.providedSigns(ownLimits: const [], ownSigns: const []);
    for (final kind in awaited) {
      _runs.atPlaces(kind, [
        for (final s in provided)
          if (s.kind == kind) s.at,
        // The own light is the light itself, an own crossing only the sign before it.
        if (kind == SignKind.trafficLightHere)
          for (final s in _signs)
            if (s.kind == kind && RoadSign.sameWay(s.bearing, c.heading)) s.at,
      ]);
    }
  }
}
