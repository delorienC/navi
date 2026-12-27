import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/parking.dart';
import '../services/street_parking.dart';
import 'parking_finder.dart';
import 'parking_permit.dart';

/// Which of all the places to park nearby are shown with a way.
class ParkingChoice {
  /// So far (m) from the goal one looks beside the road, and for car parks.
  static const _streetReach = 600.0, _reach = 1000.0;

  /// So far (m) a place for a permit is shown in addition.
  static const _beyond = 300.0;

  /// Closer together (m) it is the same car park; as far apart two stretches of
  /// one street are worth two ways.
  static const _same = 40.0, _apart = 150.0;

  static Future<List<(Parking, double)>> near(LatLng goal) async {
    final out = <(Parking, double)>[];
    try {
      final bytes = await ParkingFile.bytes();
      if (bytes != null) out.addAll((_file ??= ParkingFile(bytes)).near(goal, _reach));
      out.addAll((await StreetParkingFile.load())?.near(goal, _streetReach) ?? const []);
    } on FormatException {
      // without them
    }
    return out..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static ParkingFile? _file;
  @visibleForTesting
  static void forget() => _file = null;

  /// [near] with what lies ahead of a car that drives to [heading] first: what
  /// is behind it counts as twice as far.
  static List<(Parking, double)> ahead(List<(Parking, double)> near, LatLng me, double heading) {
    double far((Parking, double) p) =>
        p.$2 * (1.5 - math.cos((bearingDegrees(me, p.$1.at) - heading) * math.pi / 180) / 2);
    return [...near]..sort((a, b) => far(a).compareTo(far(b)));
  }

  /// At most [most] of [near] (the nearest first): one of every sort, one that
  /// is free, then the nearest, of each street one before the second. Where one
  /// needs a permit one has not got: only what room is left, but the nearest in
  /// any case if it is close, and none in the town of the own permit.
  static List<ParkingOffer> pick(
    List<(Parking, double)> near, {
    required bool motorbike,
    Set<LatLng> driven = const {},
    int most = 4,
  }) {
    final permit = ParkingPermit.instance;
    final open = <(Parking, double)>[], foreign = <(Parking, double)>[];
    for (final p in near) {
      if (driven.contains(p.$1.at) || (motorbike ? _garage(p.$1) : p.$1.kind == ParkingKind.motorbike)) continue;
      switch (permit.use(p.$1)) {
        case ParkingUse.open || ParkingUse.mine:
          open.add(p);
        case ParkingUse.permit when !permit.near(p.$1.at):
          foreign.add(p);
        case ParkingUse.permit || ParkingUse.never:
      }
    }
    final out = <(Parking, double)>[];
    bool fits(Parking p, {required bool newStreet}) => out.every((o) {
      final d = distanceMeters(o.$1.at, p.at);
      if (p.kind != ParkingKind.street || o.$1.kind != ParkingKind.street) return o.$1.kind != p.kind || d >= _same;
      return p.name == o.$1.name && p.name.isNotEmpty ? !newStreet && d >= _apart : d >= _same;
    });
    void take(Iterable<(Parking, double)> from, int room) {
      for (final newStreet in [true, false]) {
        for (final p in from) {
          if (out.length < room && !out.contains(p) && fits(p.$1, newStreet: newStreet)) out.add(p);
        }
      }
    }

    for (final sort in <bool Function(Parking)>[
      (p) => p.kind == ParkingKind.street,
      (p) => p.kind == ParkingKind.open,
      _garage,
      (p) => p.kind == ParkingKind.motorbike,
    ]) {
      take(open.where((p) => sort(p.$1)), out.length + 1);
    }
    if (!out.any((p) => permit.freeNow(p.$1))) {
      take(open.where((p) => permit.freeNow(p.$1)), math.min(out.length + 1, most));
    }
    take(open, most);
    take(foreign, most);
    take(foreign.where((p) => p.$2 <= _beyond), out.any((p) => foreign.contains(p)) ? 0 : out.length + 1);
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (place, d) in out) (place: place, walk: d * ParkingFinder.ways)];
  }

  static bool _garage(Parking p) => p.kind == ParkingKind.multiStorey || p.kind == ParkingKind.underground;
}
