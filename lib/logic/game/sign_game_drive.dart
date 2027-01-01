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

  /// The sign of [kind] at [at] is shown [meters] long, as nothing tells where its place is.
  void showFor(SignKind kind, LatLng at, double? bearing, int meters) {
    final sign = _signs.where((s) => s.kind == kind && s.isAt(at, bearing, within: SignGame.sameWithin)).lastOrNull;
    if (sign == null) return;
    _runs.start(sign, shownFor: meters);
    _changed();
  }

  /// One fix of [c]: counts down the signs with a length.
  void drive(NaviController c) {
    final pos = c.me;
    _speed = c.speed;
    if (!shows || pos == null) return;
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
    if (_runs.awaitsLight) {
      _runs.atLights([
        for (final s in c.way.providedSigns(ownLimits: const [], ownSigns: const []))
          if (s.kind == SignKind.trafficLightHere) s.at,
        for (final s in _signs)
          if (s.kind == SignKind.trafficLightHere && RoadSign.sameWay(s.bearing, c.heading)) s.at,
      ]);
    }
  }
}
