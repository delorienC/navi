import 'dart:async';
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

  /// What was left of the old route when it was asked last.
  List<LatLng> kept = const [];
  WishPhone(this.file, {this.lights = const [], this.scenery, this.start}) : super(() async => [file]);

  @override
  Future<LocalAnswer> route(
    LatLng from,
    LatLng to, {
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
    double? startBearing,
    int bearingRange = 60,
  }) async => OfflineRouter.calculate([file], [from, ...via, to], startBearing, bearingRange, avoid: avoid);

  @override
  Future<List<RouteResult?>?> toEach(
    LatLng from,
    List<List<LatLng>> targets, {
    double? heading,
    List<List<LatLng>> closed = const [],
  }) async => OfflineRouter.calculateEach([file], from, targets, heading: heading, closed: closed);

  /// With [endless] the options never come; [running] counts who still waits.
  var endless = false, running = 0;

  @override
  Stream<List<RouteResult>> options(LatLng from, LatLng to, {List<List<LatLng>> closed = const []}) => endless
      ? StreamController<List<RouteResult>>(onListen: () => running++, onCancel: () => running--).stream
      : _options(from, to, closed);

  Stream<List<RouteResult>> _options(LatLng from, LatLng to, List<List<LatLng>> closed) async* {
    final plain = await wished(from, to, RouteWish.plain, closed: closed);
    yield plain;
    if (plain.isEmpty) return;
    for (final w in RouteWish.nice) {
      yield await wished(from, to, [w], closed: closed);
    }
  }

  @override
  Future<List<RouteResult>> wished(
    LatLng from,
    LatLng to,
    List<RouteWish> wishes, {
    double? heading,
    List<LatLng> avoid = const [],
    List<List<LatLng>> refused = const [],
    List<LatLng> back = const [],
    List<List<LatLng>> closed = const [],
    List<LatLng> keep = const [],
  }) async {
    asked.add(wishes);
    kept = keep;
    return OfflineRouter.calculateWishes(
      [file],
      WishJob(
        [from, to],
        wishes,
        heading: heading,
        avoid: avoid,
        refused: refused,
        back: back,
        closed: closed,
        lights: lights,
        scenery: scenery,
        start: start,
        keep: keep,
      ),
    );
  }
}
