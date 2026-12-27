// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import '../services/geocoding_service.dart';
import '../services/location_service.dart';
import '../services/routing_service.dart';
import '../services/storage_service.dart';
import '../services/moon.dart';
import '../services/way_store.dart';
import '../texts_local_route.dart';
import '../texts_offline.dart';
import '../texts_screen.dart';
import 'return_route.dart';
import 'route_options.dart';
import 'camera_request.dart';
import 'mode_routes.dart';
import 'parking_finder.dart';
import 'place_search.dart';
import 'traffic_watch.dart';

export 'mode_routes.dart' show ScenicSearch;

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

  /// The way back, saved on the phone for use without network.
  final ReturnRoutes _returns;

  /// Said at "An"; said at "An" and "Nur Warnungen".
  final void Function(String) _say;
  final void Function(String) _warn;

  /// Called when a fresh route came after a wait (the saved one is replaced).
  final void Function(List<RouteResult>) _onFresh;

  Place? dest;
  TravelMode mode = TravelMode.car;

  /// The routes of the mode chosen, and those of the others looked at.
  ModeRoutes _set = ModeRoutes();
  final _others = <TravelMode, ModeRoutes>{};
  List<RouteResult> get routes => _set.routes;
  set routes(List<RouteResult> r) => _set.routes = r;
  int get selected => _set.selected;
  set selected(int i) => _set.selected = i;
  RouteWish get wish => _set.wish;
  set wish(RouteWish w) => _set.wish = w;
  bool get optionsPending => _set.optionsPending;
  ScenicSearch nice(RouteWish w) => _set.nice(w);
  bool get anyNice => RouteWish.nice.any((w) => nice(w) != ScenicSearch.off);

  /// Nothing kept fits any more, nothing running may write.
  void _forget() {
    driving();
    _set = ModeRoutes();
  }

  bool routing = false;
  String? routeError;
  bool showSteps = false;

  /// The destination is set, but there was no network for the route: Navi
  /// keeps trying by itself (5, 10, 20, then every 30 seconds).
  bool waitingForNet = false;

  /// While waiting: why the phone could not calculate the route itself.
  String? netNote;
  Timer? _retry;
  int _retries = 0;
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
    ReturnRoutes? returns,
    void Function(String)? say,
    void Function(String)? warn,
    void Function(List<RouteResult>)? onFresh,
  })  : _returns = returns ?? ReturnRoutes(ReturnRoutes.overrideDir ?? DiskWayDir(folder: 'return_route')),
        _say = say ?? ((_) {}),
        _warn = warn ?? ((_) {}),
        _onFresh = onFresh ?? ((_) {}), _geocoder = geocoder,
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
    _forget();
    _search.onChanged(_search.query);
  }

  /// The car parks at the destination.
  late final parking = ParkingFinder(this);

  /// On the drive: leads to [p] instead and says [say]. The error if there is
  /// no way; then everything stays.
  Future<String?> redirect(Place p, {double? heading, required String say}) async {
    final from = _position(), before = dest;
    if (from == null) return ScreenTexts.waitingForPosition;
    try {
      final found = await _router.route(from, p.location, mode: mode, alternatives: false, startBearing: heading);
      if (_disposed() || !identical(before, dest)) return null; // ended meanwhile
      dest = p;
      wish = RouteWish.fastest;
      _onFresh(found);
      _say(say);
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// The way from [from] to each of [targets] (see [RoutingService.toEach]).
  Future<List<RouteResult?>> waysTo(LatLng from, List<List<LatLng>> to, {double? heading}) => _router.toEach(from, to, mode: mode, heading: heading);

  void submitSearch(String text) {
    if (_search.submit(text) case final first?) selectPlace(first);
  }

  Future<void> selectPlace(Place p) async {
    _destSeq++;
    _search.show(p.name);
    dest = p;
    _forget();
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
    dest = Place(name: ScreenTexts.searching, subtitle: '', location: point);
    _forget();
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
    _forget();
    dest = null;
    _stopWaiting();
  }

  void _stopWaiting() {
    _retry?.cancel();
    _retry = null;
    _retries = 0;
    waitingForNet = false;
    netNote = null;
  }

  void dispose() {
    driving();
    _retry?.cancel();
    parking.dispose();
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
          ? ScreenTexts.waitingForPosition
          : ScreenTexts.noPosition;
      _changed();
      return;
    }
    final seq = ++_routeSeq;
    _stopWaiting();
    routing = true;
    routeError = null;
    _changed();
    try {
      final found = await _router.route(from, target.location, mode: mode);
      if (_disposed() || seq != _routeSeq) return; // a newer request has replaced this one
      _take(found, from, target.location);
      routing = false;
      _changed();
      if (found.first.offline) _warn(LocalRouteTexts.spoken);
      unawaited(_traffic.load(found.first));
      if (fit) _camera(CameraAction.fitRoute);
      if (mode.motor && _router.canWish) unawaited(_moreRoutes(from, target.location));
    } catch (e) {
      if (_disposed() || seq != _routeSeq) return;
      routing = false;
      if (e is RoutingException && e.unreachable) {
        await _noNetwork(from, target, seq, fit, e.note);
        return;
      }
      routeError = e.toString();
      _changed();
    }
  }

  void _take(List<RouteResult> found, LatLng from, LatLng to) {
    _set.stop();
    _set = ModeRoutes()
      ..routes = nameRoutes(found)
      ..found(from, to, DateTime.now());
  }

  /// The fastest route is on the screen; the phone looks for the shortest, the
  /// easy and the economical one. If it cannot, the other routes of the server
  /// are shown. It goes on while the driver looks at another mode.
  Future<void> _moreRoutes(LatLng from, LatLng to) async {
    final set = _set, by = mode;
    final server = set.routes;
    set
      ..routes = [server.first]
      ..optionsPending = true
      ..lookForNice();
    _changed();
    final options = StreamIterator(_router.options(from, to, mode: by));
    set.onStop = options.cancel;
    final wished = await options.moveNext() ? options.current : const <RouteResult>[];
    if (_disposed() || !set.live) return;
    set.optionsPending = false;
    if (wished.isEmpty) set.noNice(); // no roads on the phone here
    set.routes = wished.isEmpty ? server : mergeOptions(server.first, wished);
    _changed();
    if (wished.isEmpty) return;
    final phone = wished.where((r) => r.wishes.contains(RouteWish.fastest)).firstOrNull;
    // After the others: they take the longest, and nobody need wait for them.
    for (final w in RouteWish.nice) {
      final found = await options.moveNext() ? options.current.firstOrNull : null;
      if (_disposed() || !set.live) return;
      set.niceDone(w, found, fastest: phone, dark: !canSee(lightClock(), from));
      _changed();
    }
  }

  /// The drive begins: the routes to choose from do not change any more.
  void driving() {
    for (final s in [_set, ..._others.values]) {
      s.stop();
    }
    _others.clear();
  }

  /// No network: the destination stays. A saved way back is used if it fits;
  /// Navi tries again by itself until a route comes.
  Future<void> _noNetwork(LatLng from, Place target, int seq, bool fit, String? note) async {
    final saved = await _returns.pick(from, target.location, mode.routed);
    if (_disposed() || seq != _routeSeq) return;
    waitingForNet = true;
    netNote = note;
    if (saved != null) {
      routes = [saved];
      selected = 0;
      if (fit) _camera(CameraAction.fitRoute);
    }
    _warn(OfflineTexts.noNetNewDestinationSpoken);
    _scheduleRetry(target, seq);
    _changed();
  }

  static const _retryWaits = [5, 10, 20, 30];

  /// How long a wait of [seconds] lasts (tests make it short).
  @visibleForTesting
  static Duration Function(int seconds) retryDelay = (s) => Duration(seconds: s);

  void _scheduleRetry(Place target, int seq) {
    final wait = _retryWaits[_retries < _retryWaits.length ? _retries : _retryWaits.length - 1];
    _retries++;
    _retry?.cancel();
    _retry = Timer(retryDelay(wait), () => _tryAgain(target, seq));
  }

  Future<void> _tryAgain(Place target, int seq) async {
    if (_disposed() || seq != _routeSeq || dest != target || !waitingForNet) return;
    final from = _position();
    if (from == null) return _scheduleRetry(target, seq);
    try {
      final found = await _router.route(from, target.location, mode: mode);
      if (_disposed() || seq != _routeSeq) return;
      final hadRoute = routes.isNotEmpty;
      _stopWaiting();
      _take(found, from, target.location);
      _changed();
      unawaited(_traffic.load(found.first));
      if (found.first.offline) {
        _warn(LocalRouteTexts.spoken);
      } else if (!hadRoute) {
        _say(OfflineTexts.routeArrivedSpoken);
      }
      _onFresh(found);
    } catch (e) {
      if (_disposed() || seq != _routeSeq) return;
      if (e is RoutingException && e.unreachable) return _scheduleRetry(target, seq);
      _stopWaiting();
      routeError = e.toString();
      _changed();
    }
  }

  /// A navigation along [navigated] starts: the way back is saved.
  Future<void> saveReturnRoute(RouteResult navigated) => _returns.saveBack(_router, navigated, mode);

  void selectRoute(int index) {
    if (index >= routes.length) return;
    selected = index;
    wish = routes[index].wishes.firstOrNull ?? RouteWish.fastest;
    _changed();
    unawaited(_traffic.load(routes[index]));
    _camera(CameraAction.fitRoute);
  }

  void setMode(TravelMode m) {
    if (m == mode) return;
    if (_set.live) _others[mode] = _set;
    mode = m;
    _storage.setTravelMode(m);
    final kept = _others.remove(m), to = dest;
    if (kept == null || to == null || !kept.fits(_position(), to.location, DateTime.now())) {
      kept?.stop();
      _set = ModeRoutes();
      _changed();
      calculateRoute();
      return;
    }
    _routeSeq++; // what is asked for the other mode comes too late
    _stopWaiting();
    _set = kept;
    routing = false;
    routeError = null;
    _changed();
    unawaited(_traffic.load(kept.routes[kept.selected]));
    _camera(CameraAction.fitRoute);
  }

  void toggleSteps() {
    showSteps = !showSteps;
    _changed();
  }
}
