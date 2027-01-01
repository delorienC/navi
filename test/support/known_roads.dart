import 'package:latlong2/latlong.dart';
import 'package:navi/logic/way_watch.dart';
import 'package:navi/services/geo_math.dart';

/// The only road is known: it goes north on 10.0. Without it the way ahead is short.
void knowNorthRoad() => WayWatch.testRoads = (me, heading) {
  final onIt = distanceMeters(me, LatLng(me.latitude, 10)) <= 25 && angleBetween(heading, 0) <= 45;
  return onIt ? [LatLng(me.latitude - .0005, 10), LatLng(me.latitude + .015, 10)] : const [];
};

void forgetRoads() => WayWatch.testRoads = null;
