// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geocoding_service.dart';
import '../services/location_service.dart';
import '../services/routing_service.dart';
import '../services/storage_service.dart';
import 'camera_request.dart';
import 'place_search.dart';
import 'traffic_watch.dart';

/// The destination and the routes to it: choosing a place, fetching routes,
/// the travel mode. It knows nothing of the navigation itself; what it needs of
/// the controller comes in as functions.
class DestinationPlanner {
  final GeocodingService _geocoder;
  final RoutingService _router;
  final StorageService _storage;
  final PlaceSearch _search;
  final TrafficWatch _traffic;
  final LatLng? Function() _position;
  final LocationAccess? Function() _access;
  final bool Function() _disposed;
  final void Function() _changed;
  final void Function(CameraAction, [LatLng?]) _camera;

  /// Called when choosing a place takes the map off the driver's position.
  final void Function() _onUnfollow;

  Place? dest;
  TravelMode mode = TravelMode.car;
  List<RouteResult> routes = [];
  int selected = 0;
  bool routing = false;
  String? routeError;
  bool showSteps = false;
  int _destSeq = 0;
  int _routeSeq = 0;

  DestinationPlanner({
    required GeocodingService geocoder,
    required RoutingService router,
    required StorageService storage,
    required PlaceSearch search,
    required TrafficWatch traffic,
    required LatLng? Function() position,
    required LocationAccess? Function() access,
    required bool Function() disposed,
    required void Function() changed,
    required void Function(CameraAction, [LatLng?]) camera,
    required void Function() onUnfollow,
  })  : _geocoder = geocoder,
        _router = router,
        _storage = storage,
        _search = search,
        _traffic = traffic,
        _position = position,
        _access = access,
        _disposed = disposed,
        _changed = changed,
        _camera = camera,
        _onUnfollow = onUnfollow;

  RouteResult? get route => routes.isEmpty ? null : routes[selected];

  /// Tapping into the field with a destination set starts a new search.
  void reopenSearch() {
    if (dest == null) return;
    dest = null;
    routes = [];
    _search.onChanged(_search.query);
  }

  void submitSearch(String text) {
    final first = _search.submit(text);
    if (first != null) selectPlace(first);
  }

  Future<void> selectPlace(Place p) async {
    _destSeq++;
    _search.show(p.name);
    dest = p;
    routes = [];
    routeError = null;
    showSteps = false;
    _onUnfollow();
    _changed();
    _camera(CameraAction.showPlace, p.location);
    unawaited(_search.remember(p));
    await calculateRoute();
  }

  Future<void> setDestinationAt(LatLng point) async {
    final seq = ++_destSeq;
    dest = Place(name: 'Wird gesucht …', subtitle: '', location: point);
    routes = [];
    _onUnfollow();
    _changed();
    final place = await _geocoder.reverse(point);
    if (_disposed() || seq != _destSeq) return;
    _search.show(place.name);
    dest = place;
    _changed();
    await calculateRoute();
  }

  /// Forgets the destination and its routes (after the navigation ended).
  void reset() {
    _destSeq++;
    _routeSeq++;
    dest = null;
    routes = [];
  }

  void closeDestination() {
    reset();
    routeError = null;
    routing = false;
    _traffic.clear();
    _search.clear();
  }

  Future<void> calculateRoute({bool fit = true}) async {
    final target = dest;
    if (target == null) return;
    final from = _position();
    if (from == null) {
      routeError = _access() == LocationAccess.granted
          ? 'Warte auf GPS-Position …'
          : 'Standort nicht verfügbar. Bitte Standortzugriff erlauben.';
      _changed();
      return;
    }
    final seq = ++_routeSeq;
    routing = true;
    routeError = null;
    _changed();
    try {
      final found = await _router.route(from, target.location, mode: mode);
      if (_disposed() || seq != _routeSeq) return; // a newer request has replaced this one
      routes = found;
      selected = 0;
      routing = false;
      _changed();
      unawaited(_traffic.load(found.first));
      if (fit) _camera(CameraAction.fitRoute);
    } catch (e) {
      if (_disposed() || seq != _routeSeq) return;
      routing = false;
      routeError = e.toString();
      _changed();
    }
  }

  void selectRoute(int index) {
    selected = index;
    _changed();
    unawaited(_traffic.load(routes[index]));
    _camera(CameraAction.fitRoute);
  }

  void setMode(TravelMode m) {
    if (m == mode) return;
    mode = m;
    _changed();
    _storage.setTravelMode(m);
    calculateRoute();
  }

  void toggleSteps() {
    showSteps = !showSteps;
    _changed();
  }
}
