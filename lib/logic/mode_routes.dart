import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import '../services/geo_math.dart';
import 'route_options.dart';

/// How far the search for one of [RouteWish.nice] is; [off]: the phone cannot look.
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

  final _nice = <RouteWish, ScenicSearch>{};

  /// Whether there is a route for one of [RouteWish.nice]; its card shows it.
  ScenicSearch nice(RouteWish wish) => _nice[wish] ?? ScenicSearch.off;

  void lookForNice() => _nice.addAll({for (final w in RouteWish.nice) w: ScenicSearch.running});
  void noNice() => _nice.clear();

  /// The search for [wish] is done. [fastest]: the phone's fastest route.
  void niceDone(RouteWish wish, RouteResult? route, {required RouteResult? fastest, required bool dark}) {
    if (route != null) {
      routes = withNice(routes, route, fastest);
      // The one chosen before has turned out to be the same way.
      if (routes[selected].wishes.contains(wish)) this.wish = wish;
    }
    _nice[wish] = route != null ? ScenicSearch.found : (dark ? ScenicSearch.noneInTheDark : ScenicSearch.none);
  }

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
    return routes.isNotEmpty &&
        a != null &&
        at != null &&
        from != null &&
        _to == to &&
        now.difference(at) < _keep &&
        distanceMeters(a, from) <= _moved;
  }

  /// Ends the calculation that still runs for these routes.
  void Function()? onStop;

  void stop() {
    onStop?.call();
    onStop = null;
    live = optionsPending = false;
    _nice.removeWhere((_, s) => s == ScenicSearch.running);
  }
}
