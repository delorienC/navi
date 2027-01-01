import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/storage_service.dart';
import 'game/road_sign.dart';
import 'trip_what.dart';

/// Plates the driver has added on the check page that say that a sign is not simply for
/// this road: an arrow, lorries only, when wet. The camera takes them as read when it
/// sees the sign there again. Kept on the phone.
class PlateMemory {
  /// A sign within this distance (m) is the one meant.
  static const near = 40.0;
  static const _most = 300;

  final StorageService _storage;
  PlateMemory(this._storage) {
    unawaited(loaded);
  }

  var _spots = <_Spot>[];
  late final Future<void> loaded = _load();

  Future<void> _load() async {
    final stored = [for (final s in await _storage.platesAdded()) ?_Spot.decode(s)];
    _spots = [...stored, ..._spots];
  }

  /// What the driver said stands below [what] at [at]; null for nothing.
  SignPlate? at(TripWhat what, LatLng at, double? bearing) => _spots
      .where((s) => s.what == what && distanceMeters(s.at, at) <= near && RoadSign.sameWay(s.bearing, bearing))
      .lastOrNull
      ?.plate;

  /// [plate] null: nothing stands there.
  Future<void> put(TripWhat what, LatLng at, double? bearing, SignPlate? plate) async {
    await loaded;
    _spots.removeWhere(
      (s) => s.what == what && distanceMeters(s.at, at) <= near && RoadSign.sameWay(s.bearing, bearing),
    );
    if (plate != null) _spots.add(_Spot(what, at, bearing, plate));
    if (_spots.length > _most) _spots.removeAt(0);
    await _save();
  }

  Future<void> clear() async {
    await loaded;
    _spots.clear();
    await _save();
  }

  Future<void> _save() => _storage.setPlatesAdded([for (final s in _spots) s.encode()]);
}

class _Spot {
  final TripWhat what;
  final LatLng at;
  final double? bearing;
  final SignPlate plate;
  const _Spot(this.what, this.at, this.bearing, this.plate);

  String get _sign => what.signKind?.name ?? '${what.limit}';

  String encode() => [_sign, plate.kind.name, at.latitude, at.longitude, ?bearing].join('|');

  /// Null for something this version does not know.
  static _Spot? decode(String raw) {
    final p = raw.split('|');
    if (p.length < 4) return null;
    final limit = int.tryParse(p[0]), kind = PlateKind.values.asNameMap()[p[1]];
    final what = limit != null ? TripWhat.limit(limit) : TripWhat.fromJson({'kind': 'sign', 'sign': p[0]});
    final lat = double.tryParse(p[2]), lon = double.tryParse(p[3]);
    if (what == null || kind == null || lat == null || lon == null) return null;
    return _Spot(what, LatLng(lat, lon), p.length > 4 ? double.tryParse(p[4]) : null, (kind: kind, value: 0));
  }
}
