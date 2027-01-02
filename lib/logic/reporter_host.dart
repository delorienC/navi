import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/navigation_engine.dart';
import 'navi_controller.dart';
import 'road_reporter.dart';

/// What the road reporter may ask of the controller.
class ControllerReporterHost implements ReporterHost {
  final NaviController _c;
  ControllerReporterHost(this._c);

  @override
  NavigationEngine? get engine => _c.engine;
  @override
  LatLng? get me => _c.me;
  @override
  LatLng? get destination => _c.dest?.location;
  @override
  double? get heading => _c.heading;
  @override
  double get along => _c.along;
  @override
  int? get ownLimit {
    final own = _c.limits.own, sign = own.sign;
    return own.active && sign != null && sign > 0 ? sign : null;
  }

  @override
  bool get disposed => _c.isDisposed;
  @override
  void adopt(RouteResult route) => _c.session.adoptSingle(route);
}
