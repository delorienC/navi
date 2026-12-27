import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/parking.dart';
import '../services/storage_service.dart';

/// May one park there now?
enum ParkingUse { open, mine, permit, never }

/// The driver's own permit for the zone where they live. It is kept on the
/// phone only, with the town it is for: every town has a zone 7.
class ParkingPermit extends ChangeNotifier {
  static final instance = ParkingPermit();

  /// So far (m) from where it was set a zone of that name is the same one.
  static const _reach = 20000.0;

  String zone = '';
  LatLng? _town;
  bool _loaded = false;

  /// Tests set the time: else they would depend on the hour they run at.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  Future<void> load() async {
    if (_loaded) return;
    final (kept, town) = await StorageService().permit();
    if (_loaded) return;
    _loaded = true;
    zone = kept;
    _town = town;
  }

  /// [town]: where the zone is, to a kilometre or so; empty [value]: no permit.
  Future<void> set(String value, LatLng? town) async {
    _loaded = true;
    zone = value.trim();
    _town = zone.isEmpty || town == null
        ? null
        : LatLng((town.latitude * 100).round() / 100, (town.longitude * 100).round() / 100);
    notifyListeners();
    await StorageService().setPermit(zone, _town);
  }

  @visibleForTesting
  void forget() {
    zone = '';
    _town = null;
    _loaded = false;
    now = DateTime.now;
  }

  /// In the town of the permit.
  bool near(LatLng at) => zone.isNotEmpty && (_town == null || distanceMeters(_town!, at) <= _reach);

  ParkingUse use(Parking p) {
    final rule = p.rule;
    if (rule == null) return ParkingUse.open;
    if (rule.permit && rule.zone.toLowerCase() == zone.toLowerCase() && near(p.at)) return ParkingUse.mine;
    if (rule.hours.known && !rule.hours.contains(now())) return ParkingUse.open;
    return rule.permit ? ParkingUse.permit : ParkingUse.never;
  }

  /// Costs nothing at this hour, as far as the map says.
  bool freeNow(Parking p) =>
      p.fee == ParkingFee.free || p.fee == ParkingFee.paid && (p.paidAt?.known ?? false) && !p.paidAt!.contains(now());
}
