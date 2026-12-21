import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geocoding_service.dart';
import '../services/keep_awake.dart';
import '../services/location_service.dart';
import '../services/navigation_engine.dart';
import '../services/osm_notes_service.dart';
import '../services/overpass_service.dart';
import '../services/routing_service.dart';
import '../services/storage_service.dart';
import '../services/traffic_service.dart';
import '../services/voice_service.dart';
import '../texts.dart';
import 'camera_request.dart';
import 'drive_notes.dart';
import 'note_prompt.dart';
import 'note_send.dart';
import 'place_search.dart';
import 'rerouter.dart';
import 'road_report.dart';
import 'road_reporter.dart';
import 'gps_tracker.dart';
import 'simulation.dart';
import 'speed_watch.dart';
import 'traffic_watch.dart';

/// Everything the map screen decides: position, search, route, navigation,
/// simulation and new routes. It knows no widgets; the services come in through
/// the constructor so tests can replace what has no place in a test.
class NaviController extends ChangeNotifier {
  final GeocodingService _geocoder;
  final RoutingService _router;
  final StorageService _storage;
  final VoiceService _voice;
  final KeepAwake _awake;
  final OsmNotesService _osmNotes;
  final DateTime Function() _now;

  /// How long the navigation stays on after arriving before it ends itself.
  final Duration arrivalTimeout;

  /// Called when the camera should move; the screen sets it.
  void Function(CameraRequest request)? onCamera;

  NaviController({
    LocationService? location,
    GeocodingService? geocoder,
    RoutingService? router,
    StorageService? storage,
    VoiceService? voice,
    KeepAwake? keepAwake,
    OverpassService? overpass,
    TrafficService? traffic,
    OsmNotesService? osmNotes,
    DateTime Function()? now,
    this.arrivalTimeout = const Duration(minutes: 3),
  })  : _geocoder = geocoder ?? GeocodingService(),
        _router = router ?? RoutingService(),
        _storage = storage ?? StorageService(),
        _voice = voice ?? VoiceService(),
        _awake = keepAwake ?? KeepAwake(),
        _osmNotes = osmNotes ?? OsmNotesService(),
        _now = now ?? DateTime.now {
    gps = GpsTracker(
      location ?? LocationService(),
      onFix: _onPosition,
      onChange: _changed,
      fullAccuracy: () => navigating && !_arrivalHandled,
      simulating: () => _simulation != null,
      hasPosition: () => _me != null,
    );
    _rerouter = Rerouter(_router, _now);
    search = PlaceSearch(_geocoder, _storage, () => _me ?? mapCenter?.call())
      ..addListener(_changed);
    reporter = RoadReporter(
      routing: _router,
      storage: _storage,
      now: _now,
      onChange: _onReportsChanged,
      onRemoved: notes.forgetReport,
      navigation: _ReporterHost(this),
    );
    prompt = NotePrompt(_now, _changed);
    limits = SpeedWatch(overpass ?? OverpassService(),
        storage: _storage,
        now: _now,
        onChange: _changed,
        onOwnSet: (at, own, map) => notes.addOwnLimit(at, own, map, _now()));
    this.traffic = TrafficWatch(traffic ?? TrafficService(), _onTrafficChanged);
  }

  /// The centre of the map, for searching when no position is known yet.
  LatLng? Function()? mapCenter;

  bool _disposed = false;

  // Position
  LatLng? _me;
  double? _heading;
  double _speed = 0;
  double _accuracy = 20;
  bool _follow = true;

  /// The search field and the saved places.
  late final PlaceSearch search;
  late final GpsTracker gps;
  late final Rerouter _rerouter;

  /// Speed limit and the reports of the Autobahn API for the current route.
  late final SpeedWatch limits;
  late final TrafficWatch traffic;

  /// Roadworks, closures and jams the driver reported.
  late final RoadReporter reporter;
  RoadReports get reports => reporter.reports;

  /// What the driver entered during the drive, and the list after it.
  final notes = DriveNotes();
  late final NotePrompt prompt;
  DateTime _driveStart = DateTime.fromMillisecondsSinceEpoch(0);

  /// The list after the drive, for sending: only on a tap of the driver.
  NoteSend noteSend(List<DriveNote> list) =>
      NoteSend(list, service: _osmNotes, storage: _storage);

  void _onReportsChanged() {
    if (navigating) notes.syncReports(reports.all, since: _driveStart);
    _changed();
  }

  // Destination and route
  Place? _dest;
  int _destSeq = 0;
  int _routeSeq = 0;
  TravelMode _mode = TravelMode.car;
  List<RouteResult> _routes = [];
  int _selected = 0;
  bool _routing = false;
  String? _routeError;
  bool _showSteps = false;

  // Navigation
  NavigationEngine? _engine;
  NavState? _nav;
  bool _rerouting = false;
  bool _voiceOn = true;
  bool _headUp = false;
  bool _headUpHintSeen = false;
  Timer? _arrivalTimer;
  bool _arrivalHandled = false;
  Simulation? _simulation;

  LatLng? get me => _me;
  double? get heading => _heading;
  double get speed => _speed;
  LocationAccess? get access => gps.access;
  bool get follow => _follow;

  Place? get dest => _dest;
  TravelMode get mode => _mode;
  List<RouteResult> get routes => _routes;
  int get selected => _selected;
  RouteResult? get route => _routes.isEmpty ? null : _routes[_selected];
  bool get routing => _routing;
  String? get routeError => _routeError;
  bool get showSteps => _showSteps;

  bool get navigating => _engine != null;

  /// Metres driven along the route; 0 before the navigation starts.
  double get along {
    final engine = _engine, nav = _nav;
    return engine == null || nav == null ? 0 : engine.route.lineLength - nav.remainingDistance;
  }
  NavigationEngine? get engine => _engine;
  NavState? get nav => _nav;
  bool get rerouting => _rerouting;

  /// A new route could not be fetched; the old one stays.
  bool get rerouteFailed => _rerouter.failed;
  bool get voiceOn => _voiceOn;

  /// Says [text] if the voice is on.
  void say(String text) => _voice.say(text);
  bool get gpsLost => gps.lost;
  bool get headUp => _headUp;
  bool get headUpHintSeen => _headUpHintSeen;
  bool get simulating => _simulation != null;

  void _changed() {
    if (_disposed) return;
    notifyListeners();
  }

  /// New reports: a closure on the route is said once.
  void _onTrafficChanged() {
    if (navigating && !_arrivalHandled) {
      for (final _ in traffic.takeNewClosures(along)) {
        _voice.say(Texts.closureAnnouncement);
      }
    }
    _changed();
  }

  void _camera(CameraAction action, [LatLng? point]) =>
      onCamera?.call(CameraRequest(action, point));

  @override
  void dispose() {
    _disposed = true;
    gps.dispose();
    _simulation?.stop();
    _arrivalTimer?.cancel();
    prompt.dispose();
    _voice.stop();
    _awake.set(false);
    limits.dispose();
    traffic.clear();
    super.dispose();
  }

  Future<void> loadStored() async {
    await search.loadSaved();
    final mode = await _storage.travelMode();
    final voice = await _storage.voiceOn();
    final hintSeen = await _storage.headUpHintSeen();
    if (_disposed) return;
    _mode = mode;
    _voiceOn = voice;
    _headUpHintSeen = hintSeen;
    _voice.enabled = voice;
    _changed();
  }

  // ───────────────────────── Position ─────────────────────────

  Future<void> startLocation() => gps.start();

  void _onPosition(Position p) {
    applyPosition(
      LatLng(p.latitude, p.longitude),
      heading: (p.speed > 1.0 && p.heading >= 0) ? p.heading : null,
      speed: math.max(0, p.speed),
      accuracy: p.accuracy,
      time: p.timestamp,
    );
  }

  /// Takes a new position (from the GPS or the simulation).
  void applyPosition(LatLng pos,
      {double? heading, double speed = 0, double accuracy = 10, DateTime? time}) {
    final first = _me == null;
    _me = pos;
    _speed = speed;
    prompt.onSpeed(speed * 3.6);
    _accuracy = accuracy;
    if (heading != null) _heading = heading;
    gps.watch();

    final engine = _engine;
    if (engine != null) {
      final st = engine.update(pos, accuracy: accuracy, speed: speed, heading: heading, time: time);
      _nav = st;
      // On the route the arrow and the map follow the road: steadier than
      // the GPS course, which some phones send as 0 (north) when unsure.
      if (!st.offRoute) _heading = st.routeBearing;
      if (!st.offRoute) _rerouter.reset();
      limits.update(pos, heading, speed, along: along);
      reporter.dropPassed(engine.route, along);
      if (engine.needsReroute) _reroute();
      if (st.arrived) _handleArrival();
    } else if (first && _dest != null && _routes.isEmpty && !_routing) {
      calculateRoute(); // the route was waiting for the first fix
    }

    _changed();
    if (first && !navigating) {
      _camera(CameraAction.jumpToMe, pos);
    } else if (_follow) {
      _camera(CameraAction.follow);
    }
  }

  void recenter() {
    _follow = true;
    _changed();
    if (_me == null) {
      startLocation();
      return;
    }
    _camera(CameraAction.follow);
  }

  void stopFollowing() {
    if (!_follow) return;
    _follow = false;
    _changed();
  }

  // ───────────────────────── Destination ─────────────────────────

  /// Tapping into the field with a destination set starts a new search.
  void reopenSearch() {
    if (_dest == null) return;
    _dest = null;
    _routes = [];
    search.onChanged(search.query);
  }

  void submitSearch(String text) {
    final first = search.submit(text);
    if (first != null) selectPlace(first);
  }

  Future<void> selectPlace(Place p) async {
    _destSeq++;
    search.show(p.name);
    _dest = p;
    _routes = [];
    _routeError = null;
    _showSteps = false;
    _follow = false;
    _changed();
    _camera(CameraAction.showPlace, p.location);
    unawaited(search.remember(p));
    await calculateRoute();
  }

  Future<void> setDestinationAt(LatLng point) async {
    if (navigating) return;
    final seq = ++_destSeq;
    _dest = Place(name: 'Wird gesucht …', subtitle: '', location: point);
    _routes = [];
    _follow = false;
    _changed();
    final place = await _geocoder.reverse(point);
    if (_disposed || seq != _destSeq) return;
    search.show(place.name);
    _dest = place;
    _changed();
    await calculateRoute();
  }

  void closeDestination() {
    _destSeq++;
    _routeSeq++;
    _dest = null;
    _routes = [];
    _routeError = null;
    _routing = false;
    traffic.clear();
    search.clear();
  }

  // ───────────────────────── Route ─────────────────────────

  Future<void> calculateRoute({bool fit = true}) async {
    final dest = _dest;
    if (dest == null) return;
    final from = _me;
    if (from == null) {
      _routeError = gps.access == LocationAccess.granted
          ? 'Warte auf GPS-Position …'
          : 'Standort nicht verfügbar. Bitte Standortzugriff erlauben.';
      _changed();
      return;
    }
    final seq = ++_routeSeq;
    _routing = true;
    _routeError = null;
    _changed();
    try {
      final routes = await _router.route(from, dest.location, mode: _mode);
      if (_disposed || seq != _routeSeq) return; // a newer request has replaced this one
      _routes = routes;
      _selected = 0;
      _routing = false;
      _changed();
      unawaited(traffic.load(routes.first));
      if (fit) _camera(CameraAction.fitRoute);
    } catch (e) {
      if (_disposed || seq != _routeSeq) return;
      _routing = false;
      _routeError = e.toString();
      _changed();
    }
  }

  void selectRoute(int index) {
    _selected = index;
    _changed();
    unawaited(traffic.load(_routes[index]));
    _camera(CameraAction.fitRoute);
  }

  void setMode(TravelMode m) {
    if (m == _mode) return;
    _mode = m;
    _changed();
    _storage.setTravelMode(m);
    calculateRoute();
  }

  void toggleSteps() {
    _showSteps = !_showSteps;
    _changed();
  }

  // ───────────────────────── Navigation ─────────────────────────

  void startNavigation({bool simulate = false}) {
    final r = route;
    if (r == null) return;
    _engine = NavigationEngine(r, onAnnounce: (t) => _voice.say(t));
    _arrivalHandled = false;
    prompt.discard();
    notes.clear();
    _driveStart = _now();
    _rerouter.reset();
    _follow = true;
    _showSteps = false;
    _awake.set(true);
    limits.start(r);
    unawaited(reports.load());
    unawaited(traffic.load(r, keepRefreshing: true));
    if (_me != null) {
      applyPosition(_me!, heading: _heading, speed: _speed, accuracy: _accuracy);
    }
    if (simulate) {
      _simulation = Simulation(r, onPosition: (p, h, s) {
        applyPosition(p, heading: h ?? _heading, speed: s, accuracy: 5);
      })
        ..start();
    } else {
      gps.subscribe(); // with navigation accuracy
    }
    _changed();
  }

  void stopNavigation() {
    prompt.hold(notes.list, kmh: _speed * 3.6);
    notes.clear();
    _simulation?.stop();
    _simulation = null;
    gps.stopWatching();
    _arrivalTimer?.cancel();
    _headUp = false;
    _engine = null;
    _nav = null;
    _rerouting = false;
    _arrivalHandled = false;
    _rerouter.reset();
    _voice.stop();
    _awake.set(false);
    limits.stop();
    reports.clear(at: _me);
    traffic.clear();
    gps.subscribe();
    _camera(CameraAction.north);
    _destSeq++;
    _routeSeq++;
    _dest = null;
    _routes = [];
    _heading = null;
    search.clear();
    if (_me != null) _camera(CameraAction.jumpToMe, _me);
  }

  /// After arriving: normal GPS accuracy, screen may turn off, and the
  /// navigation ends by itself, in case "Beenden" is forgotten.
  void _handleArrival() {
    if (_arrivalHandled) return;
    _arrivalHandled = true;
    gps.stopWatching();
    _awake.set(false);
    if (_simulation == null) gps.subscribe();
    _arrivalTimer = Timer(arrivalTimeout, () {
      if (!_disposed && navigating) stopNavigation();
    });
  }

  Future<void> _reroute() async {
    final dest = _dest, me = _me, engine = _engine;
    if (dest == null || me == null || engine == null) return;
    final attempt = await _rerouter.attempt(
      from: me,
      to: dest.location,
      mode: engine.route.mode,
      heading: _heading,
      onStart: () {
        _rerouting = true;
        _changed();
      },
      announce: () => _voice.say(Texts.rerouteAnnouncement),
      avoid: reports.blockedPoints,
    );
    if (!attempt.started) return;
    _rerouting = false;
    final routes = attempt.routes;
    if (!_disposed && routes != null && _engine == engine) {
      _routes = routes;
      _selected = 0;
      _adopt(engine, routes.first, me);
    }
    _changed();
  }

  /// The navigation goes on along [route].
  void _adopt(NavigationEngine engine, RouteResult route, LatLng me) {
    engine.replaceRoute(route);
    _nav = engine.update(me, accuracy: _accuracy, speed: _speed);
    limits.start(route);
    unawaited(traffic.load(route, keepRefreshing: true));
  }

  void toggleVoice() {
    _voiceOn = !_voiceOn;
    _voice.enabled = _voiceOn;
    if (!_voiceOn) _voice.stop();
    _storage.setVoiceOn(_voiceOn);
    _changed();
  }

  void openHeadUp() {
    _headUp = true;
    _changed();
  }

  void closeHeadUp() {
    _headUp = false;
    _changed();
  }

  void markHeadUpHintSeen() {
    _headUpHintSeen = true;
    _storage.setHeadUpHintSeen();
    _changed();
  }

  // ───────────────────────── Favourites ─────────────────────────

  Future<void> saveFavorite({required bool home}) async {
    final d = _dest;
    if (d != null) await search.saveFavorite(d, home: home);
  }

  // ───────────────────────── Location settings ─────────────────────────

  Future<void> openLocationSettings() => gps.openSettings();

  Future<void> openAppSettings() => gps.openAppSettings();
}

/// What the reporter may ask of the controller.
class _ReporterHost implements ReporterHost {
  final NaviController _c;
  _ReporterHost(this._c);

  @override
  NavigationEngine? get engine => _c._engine;
  @override
  LatLng? get me => _c._me;
  @override
  LatLng? get destination => _c._dest?.location;
  @override
  double? get heading => _c._heading;
  @override
  double get along => _c.along;
  @override
  bool get disposed => _c._disposed;
  @override
  void adopt(RouteResult route) {
    _c._routes = [route];
    _c._selected = 0;
    _c._adopt(_c._engine!, route, _c._me!);
  }
}
