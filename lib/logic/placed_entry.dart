import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'game/sign_kind.dart';

/// What "minus ... Meter" has just put behind the car, for the board on the
/// screen: signs ([kinds]) or a limit ([kmh]) or the town.
class PlacedEntry {
  /// Counts up, so the same entry twice is shown twice.
  final int id;
  final String name;
  final LatLng at;

  /// The metres the driver said.
  final int meters;
  final List<SignKind> kinds;
  final int? kmh;

  const PlacedEntry(this.id, this.name, this.at, this.meters, {this.kinds = const [], this.kmh});

  /// How far behind the car it lies now.
  double behind(LatLng me) => distanceMeters(me, at);
}

/// Holds the entry put last for as long as the screen shows it.
class PlacedNote {
  static const shownFor = Duration(seconds: 10);

  final void Function() _changed;
  PlacedNote(this._changed);

  PlacedEntry? entry;
  Timer? _timer;
  int _count = 0;

  void put(String name, LatLng at, int meters, {List<SignKind> kinds = const [], int? kmh}) {
    entry = PlacedEntry(++_count, name, at, meters, kinds: kinds, kmh: kmh);
    _timer?.cancel();
    _timer = Timer(shownFor, () {
      entry = null;
      _changed();
    });
    _changed();
  }

  void dispose() => _timer?.cancel();
}
