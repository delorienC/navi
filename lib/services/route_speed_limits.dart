import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'overpass_service.dart';
import 'route_chunks.dart';
import 'road_class.dart';
import 'speed_limit.dart';
import 'speed_limit_tracker.dart';
import 'speed_way.dart';

/// How far loading the speed limits of a route has come.
enum SpeedLimitLoad { idle, loading, done, partial, failed }

/// Speed limits for one route: loads the roads along it in a few pieces,
/// then answers from memory. Create one per route, call [load] without
/// awaiting it, and call [update] for each GPS fix.
class RouteSpeedLimits {
  final List<LatLng> _route;
  final OverpassService _service;
  final SpeedWayIndex _index = SpeedWayIndex();
  late final SpeedLimitTracker _tracker = SpeedLimitTracker(_index);

  /// Changes whenever a piece has been loaded or loading ended.
  final ValueNotifier<SpeedLimitLoad> status = ValueNotifier(SpeedLimitLoad.idle);

  bool _cancelled = false;

  RouteSpeedLimits(List<LatLng> route, {OverpassService? service})
      : _route = route,
        _service = service ?? OverpassService();

  /// Loads all pieces one after another. Never throws; a failed piece is
  /// left out (its stretch stays unknown) and the status becomes partial or
  /// failed. After a 429 no further piece is requested.
  Future<void> load() async {
    if (status.value != SpeedLimitLoad.idle) return;
    status.value = SpeedLimitLoad.loading;
    final chunks = chunkLine(simplifyLine(_route));
    var loaded = 0;
    for (final chunk in chunks) {
      if (_cancelled) return;
      try {
        _index.addAll(await _service.waysAlong(chunk, cancelled: () => _cancelled));
        loaded++;
      } on OverpassException catch (e) {
        _index.addAll(e.found); // what is known is used all the same
        if (e.rateLimited) break;
      } catch (_) {
        // Keep going: the stretch stays unknown.
      }
    }
    if (_cancelled) return;
    status.value = loaded == chunks.length
        ? SpeedLimitLoad.done
        : loaded == 0
            ? SpeedLimitLoad.failed
            : SpeedLimitLoad.partial;
  }

  /// Confirmed limit for a GPS fix. [heading] must be null when standing
  /// still. Unknown means: show nothing.
  SpeedLimit update(LatLng position, double? heading) => _tracker.update(position, heading);

  /// Limit of the road at [position] driven towards [heading], read straight
  /// from the loaded roads (no confirmation). Unknown where nothing is loaded.
  SpeedLimit limitAt(LatLng position, double heading) =>
      _index.match(position, heading)?.limit ?? SpeedLimit.unknown;

  /// How many roads are loaded; grows while pieces arrive.
  int get loadedWays => _index.length;

  /// Class of the road last matched, null if no road was matched yet.
  RoadClass? get roadClass => _tracker.roadClass;

  /// Stops loading (new route or navigation ended).
  void cancel() {
    _cancelled = true;
  }
}
