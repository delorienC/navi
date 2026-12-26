import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/offline_router.dart';

/// A phone that calculates without an isolate and remembers what was asked.
class WishPhone extends OfflineRouter {
  final String file;
  final List<int> lights;
  final Uint8List? scenery;
  final DateTime? start;
  final asked = <List<RouteWish>>[];
  WishPhone(this.file, {this.lights = const [], this.scenery, this.start}) : super(() async => [file]);

  @override
  Future<LocalAnswer> route(LatLng from, LatLng to,
          {List<LatLng> via = const [],
          List<LatLng> avoid = const [],
          double? startBearing,
          int bearingRange = 60}) async =>
      OfflineRouter.calculate([file], [from, ...via, to], startBearing, bearingRange, avoid: avoid);

  @override
  Future<List<RouteResult>> wished(LatLng from, LatLng to, List<RouteWish> wishes,
      {double? heading, List<LatLng> avoid = const [], List<List<LatLng>> refused = const [], List<List<LatLng>> closed = const [], List<LatLng> keep = const []}) async {
    asked.add(wishes);
    return OfflineRouter.calculateWishes(
        [file], WishJob([from, to], wishes, heading: heading, avoid: avoid, refused: refused, closed: closed, lights: lights, scenery: scenery, start: start, keep: keep));
  }
}
