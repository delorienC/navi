import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/navigation_engine.dart';
import 'road_reporter.dart';

/// What a question to the routing service was asked for. An answer that comes
/// after the route or the destination changed must not replace the newer one:
/// the engine alone does not tell, it stays the same when the route changes.
class RouteClaim {
  final ReporterHost _host;
  final NavigationEngine? engine;
  final RouteResult? route;
  final LatLng? destination;

  RouteClaim(this._host)
      : engine = _host.engine,
        route = _host.engine?.route,
        destination = _host.destination;

  /// The same drive to the same destination, maybe on another route.
  bool get sameGoal => !_host.disposed && engine != null && _host.engine == engine && _host.destination == destination;

  /// Nothing has changed since the question.
  bool get holds => sameGoal && identical(_host.engine!.route, route);
}
