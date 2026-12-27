import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/parking.dart';
import '../services/street_parking.dart';
import '../texts_parking.dart';
import 'destination_planner.dart';
import 'parking_permit.dart';

/// Whether the button for car parks is shown: a car, close to the destination
/// at [speed] (m/s) or there.
bool offersParking({required TravelMode mode, required double remaining, required double speed}) =>
    mode.motor && remaining <= math.max(1000, speed * 45);

/// A car park to choose and about how far (m) one walks from it.
typedef ParkingOffer = ({Parking place, double walk});

/// Looks for car parks at the destination and leads to the one chosen.
class ParkingFinder extends ChangeNotifier {
  final DestinationPlanner _plan;
  ParkingFinder(this._plan);

  /// As far (m) one looks, and up to there a free one is offered in any case.
  static const _reach = 1500.0, _freeReach = 1000.0;

  /// Closer together (m) it is the same car park, mapped twice.
  static const _same = 40.0;

  /// Streets are longer than the straight line.
  static const ways = 1.3;

  bool motorbike = false;
  List<ParkingOffer> offers = const [];
  bool searching = false;

  /// The list is on the screen: the numbers of it are on the map.
  bool open = false;

  ParkingFile? _file;
  Place? _chosen, _goal;

  /// The place one wants to go to, also while the way leads to a car park.
  Place? get goal => identical(_plan.dest, _chosen) && _chosen != null ? _goal : _plan.dest;

  Future<void> show({int count = 3}) async {
    open = searching = true;
    offers = const [];
    notifyListeners();
    motorbike = _plan.mode == TravelMode.motorbike;
    await _look(count);
  }

  Future<void> choose({required bool motorbike, int count = 3}) async {
    this.motorbike = motorbike;
    await _look(count);
  }

  Future<void> _look(int count) async {
    final at = goal?.location;
    try {
      final bytes = await ParkingFile.bytes();
      if (bytes != null) _file ??= ParkingFile(bytes);
    } on FormatException {
      _file = null;
    }
    final near = at == null ? <(Parking, double)>[] : [...?_file?.near(at, _reach)];
    // Beside the road the nearest will do: a list of streets helps nobody.
    final permit = ParkingPermit.instance;
    await permit.load();
    final street = at == null
        ? null
        : (await StreetParkingFile.load())
              ?.near(at, _freeReach)
              .where((p) => permit.use(p.$1).index <= ParkingUse.mine.index)
              .firstOrNull;
    if (street != null) {
      near
        ..add(street)
        ..sort((a, b) => a.$2.compareTo(b.$2));
    }
    offers = pick(near, motorbike: motorbike, count: count);
    searching = false;
    notifyListeners();
  }

  void close() {
    open = false;
    offers = const [];
    notifyListeners();
  }

  /// The nearest [count] of [near]; one of them is free if there is a free one
  /// not too far. A motorbike goes to its own places first, then anywhere open.
  static List<ParkingOffer> pick(List<(Parking, double)> near, {required bool motorbike, required int count}) {
    final fit = [
      for (final p in near)
        if ((p.$1.kind == ParkingKind.motorbike) == motorbike) p,
    ];
    if (motorbike) fit.addAll(near.where((p) => p.$1.kind == ParkingKind.open || p.$1.kind == ParkingKind.street));
    final single = <(Parking, double)>[];
    for (final p in fit) {
      if (single.every((o) => distanceMeters(o.$1.at, p.$1.at) >= _same)) single.add(p);
    }
    final out = single.take(count).toList();
    if (out.length == count && out.every((p) => p.$1.fee != ParkingFee.free)) {
      final free = single.where((p) => p.$1.fee == ParkingFee.free && p.$2 <= _freeReach).firstOrNull;
      if (free != null) out.last = free;
    }
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (place, d) in out) (place: place, walk: d * ways)];
  }

  /// Leads to [p]; [driving]: the navigation goes on to it. The error to show
  /// if there is no way.
  Future<String?> leadTo(Parking p, {required bool driving, double? heading}) async {
    final to = goal;
    final place = Place(name: ParkingTexts.name(p), subtitle: ParkingTexts.at(to?.name ?? ''), location: p.at);
    if (!driving) {
      _chosen = place;
      _goal = to;
      _plan.dest = place;
      await _plan.calculateRoute();
      return null;
    }
    final error = await _plan.redirect(place, heading: heading, say: ParkingTexts.spoken);
    if (error == null) {
      _chosen = place;
      _goal = to;
    }
    return error;
  }
}
