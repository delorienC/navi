import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import '../services/geo_math.dart';

/// How far the search for a scenic route is; [off]: the phone cannot look.
enum ScenicSearch { off, running, found, none, noneInTheDark }

/// The routes found for one way to travel. They are kept while the driver
/// looks at another one, so that going back needs no new calculation.
class ModeRoutes {
  List<RouteResult> routes = [];
  int selected = 0;

  /// What the driver chose; also asked for when the route is left.
  RouteWish wish = RouteWish.fastest;

  /// The phone still looks for the other routes to choose from.
  bool optionsPending = false;

  /// Whether there is a scenic route; the card shows it.
  ScenicSearch scenic = ScenicSearch.off;

  /// What is still being calculated may be written here.
  bool live = true;

  LatLng? _from, _to;
  DateTime? _at;

  void found(LatLng from, LatLng to, DateTime at) {
    _from = from;
    _to = to;
    _at = at;
  }

  /// So old the jams on the way are asked for anew.
  static const _keep = Duration(minutes: 10);

  /// The vehicle may have moved this far (m).
  static const _moved = 100.0;

  bool fits(LatLng? from, LatLng to, DateTime now) {
    final a = _from, at = _at;
    return routes.isNotEmpty && a != null && at != null && from != null && _to == to &&
        now.difference(at) < _keep && distanceMeters(a, from) <= _moved;
  }

  /// Ends the calculation that still runs for these routes.
  void Function()? onStop;

  void stop() {
    onStop?.call();
    onStop = null;
    live = optionsPending = false;
    if (scenic == ScenicSearch.running) scenic = ScenicSearch.off;
  }
}
