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
import '../services/exit_service.dart';
import '../services/overpass_service.dart';
import '../services/routing_service.dart';
import '../services/speech_listener.dart';
import '../services/storage_service.dart';
import '../services/traffic_service.dart';
import '../services/voice_service.dart';
import '../texts.dart';
import 'ahead_watch.dart';
import 'camera_request.dart';
import 'destination_planner.dart';
import 'drive_actions.dart';
import 'echo_guard.dart';
import 'voice_control.dart';
import 'voice_level.dart';
import 'note_center.dart';
import 'note_settings.dart';
import 'drive_prefs.dart';
import 'place_search.dart';
import 'reporter_host.dart';
import 'rerouter.dart';
import 'road_report.dart';
import 'road_reporter.dart';
import 'gps_tracker.dart';
import 'limit_ranking.dart';
import 'navigation_session.dart';
import 'speed_watch.dart';
import 'traffic_watch.dart';

export 'navi_controller_shortcuts.dart';

/// Everything the map screen decides: position, search, route, navigation,
/// simulation and new routes. It knows no widgets; the services come in through
/// the constructor so tests can replace what has no place in a test.
class NaviController extends ChangeNotifier {
  final GeocodingService _geocoder;
  final RoutingService _router;
  final StorageService _storage;
  final VoiceService _voice;
  final KeepAwake _awake;
  late final SpeechListener _speech;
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
    SpeechListener? speech,
    OverpassService? overpass,
    TrafficService? traffic,
    OsmNotesService? osmNotes,
    DateTime Function()? now,
    this.arrivalTimeout = const Duration(seconds: 20),
  }) : _geocoder = geocoder ?? GeocodingService(),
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
      fullAccuracy: () => navigating && !session.arrivalHandled,
      simulating: () => session.simulation != null,
      hasPosition: () => _me != null,
    );
    _rerouter = Rerouter(_router, _now);
    prefs = DrivePrefs(_storage, _voice, _changed);
    noteCenter = NoteCenter(service: _osmNotes, storage: _storage, now: _now, onChange: _changed);
    _speech = speech ?? PlatformSpeechListener(voice: _voice);
    ahead = AheadWatch(echo: EchoGuard(_now, _voice), say: prefs.warn, level: () => prefs.voiceLevel, busy: () => _voice.speaking);
    mic = VoiceControl(listener: _speech, actions: DriveActions(this), say: prefs.warn, now: _now, echo: ahead.echo)
      ..addListener(_changed);
    search = PlaceSearch(_geocoder, _storage, () => _me ?? mapCenter?.call())
      ..addListener(_changed);
    this.traffic = TrafficWatch(traffic ?? TrafficService(), _onTrafficChanged);
    plan = DestinationPlanner(
      geocoder: _geocoder,
      router: _router,
      storage: _storage,
      search: search,
      traffic: this.traffic,
      position: () => _me,
      access: () => gps.access,
      disposed: () => _disposed,
      changed: _changed,
      camera: _camera,
      onUnfollow: () => _follow = false,
      say: _voice.say, warn: prefs.warn, onFresh: (r) => navigating ? session.adoptSingle(r.first) : null,
    );
    reporter = RoadReporter(
      exits: ExitService(overpass ??= OverpassService.onDisk()), say: ahead.warn,
      routing: _router,
      storage: _storage,
      now: _now,
      onChange: _onReportsChanged,
      onRemoved: (id) => noteCenter.reportRemoved(id),
      navigation: ControllerReporterHost(this),
    );
    limits = SpeedWatch(
      overpass,
      storage: _storage,
      now: _now,
      onChange: _changed,
      onOwnSet: (at, own, map) => noteCenter.ownLimitSet(at, own, map),
      onOwnCleared: () => noteCenter.ownLimitCleared(),
    );
    session = NavigationSession(
      rerouter: _rerouter,
      plan: plan,
      limits: limits,
      traffic: this.traffic,
      reports: () => reports,
      say: _voice.say,
      changed: _changed,
      disposed: () => _disposed,
      where: () => (me: _me, heading: _heading, accuracy: _accuracy, speed: _speed),
    );
    unawaited(limits.loadMarks());
  }

  /// The centre of the map, for searching when no position is known yet.
  LatLng? Function()? mapCenter;

  bool _disposed = false;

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

  /// What the driver enters during the drive and what goes to OpenStreetMap.
  late final NoteCenter noteCenter;

  /// How often each speed value was picked; the order is frozen per drive.
  final limitRanking = LimitRanking();
  late final DrivePrefs prefs;
  NoteSettings get noteSettings => noteCenter.settings;
  Future<void> setNoteSettings(NoteSettings s) =>
      noteCenter.setSettings(s).then((_) => _changed());

  /// The hint "ahead": limits, roadworks, closures and jams on the route.
  late final AheadWatch ahead;
  /// The microphone mode: spoken commands instead of the buttons.
  late final VoiceControl mic;
  void _onReportsChanged() {
    if (navigating) noteCenter.reportsChanged(reports.all);
    _changed();
  }

  /// Destination, routes and travel mode.
  late final DestinationPlanner plan;

  late final NavigationSession session;

  LatLng? get me => _me;
  double? get heading => _heading;
  double get speed => _speed;
  LocationAccess? get access => gps.access;
  bool get follow => _follow;

  Place? get dest => plan.dest;
  TravelMode get mode => plan.mode;
  List<RouteResult> get routes => plan.routes;
  int get selected => plan.selected;
  RouteResult? get route => plan.route;
  bool get routing => plan.routing;
  String? get routeError => plan.routeError;
  bool get showSteps => plan.showSteps;

  bool get navigating => session.active;

  /// Metres driven along the route; 0 before the navigation starts.
  double get along => session.along;

  NavigationEngine? get engine => session.engine;
  NavState? get nav => session.nav;
  bool get rerouting => session.rerouting;
  bool get rerouteFailed => _rerouter.failed; // the old route stays
  VoiceLevel get voiceLevel => prefs.voiceLevel;

  void _changed() {
    if (_disposed) return;
    notifyListeners();
  }

  /// New reports: a closure on the route is said once.
  void _onTrafficChanged() {
    if (navigating && !session.arrivalHandled) {
      for (final _ in traffic.takeNewClosures(along)) {
        _voice.warn(Texts.closureAnnouncement);
      }
      unawaited(reporter.accidents.check(traffic.ahead(along, withDismissed: true)));
    }
    _changed();
  }

  void _camera(CameraAction action, [LatLng? point]) => onCamera?.call(CameraRequest(action, point));

  @override
  void dispose() {
    _disposed = true;
    gps.dispose();
    session.halt();
    plan.dispose();
    noteCenter.dispose();
    _voice.stop();
    _awake.set(false);
    limits.dispose();
    traffic.clear();
    mic.dispose();
    super.dispose();
  }

  Future<void> loadStored() async {
    await search.loadSaved();
    await noteCenter.load();
    final mode = await _storage.travelMode();
    await prefs.load(() => !_disposed);
    if (_disposed) return;
    plan.mode = mode;
    _changed();
  }

  Future<void> startLocation() => gps.start();

  void _onPosition(Position p) => applyPosition(
    LatLng(p.latitude, p.longitude),
    heading: (p.speed > 1.0 && p.heading >= 0) ? p.heading : null,
    speed: math.max(0, p.speed),
    accuracy: p.accuracy,
    time: p.timestamp,
  );

  /// Takes a new position (from the GPS or the simulation).
  void applyPosition(
    LatLng pos, {
    double? heading,
    double speed = 0,
    double accuracy = 10,
    DateTime? time,
  }) {
    final first = _me == null;
    _me = pos;
    _speed = speed;
    _accuracy = accuracy;
    if (heading != null) _heading = heading;
    gps.watch();

    final engine = session.engine;
    if (engine != null) {
      final st = engine.update(
        pos,
        accuracy: accuracy,
        speed: speed,
        heading: heading,
        time: time,
      );
      session.nav = st;
      // On the route the arrow and the map follow the road: steadier than
      // the GPS course, which some phones send as 0 (north) when unsure.
      if (!st.offRoute) _heading = st.routeBearing;
      if (!st.offRoute) _rerouter.reset();
      limits.onRouteState(offRoute: st.offRoute);
      limits.update(pos, heading, speed, along: along);
      if (!st.arrived) ahead.feed(this);
      reporter.dropPassed(engine.route, along);
      if (engine.needsReroute) session.reroute();
      if (st.arrived) _handleArrival();
    } else if (first && plan.dest != null && plan.routes.isEmpty && !plan.routing) {
      plan.calculateRoute(); // the route was waiting for the first fix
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

  /// [sendNotes]: the driver allowed the notes of this drive to go to
  /// OpenStreetMap. A simulated drive never sends.
  void startNavigation({bool simulate = false, bool sendNotes = false}) {
    final r = route;
    if (r == null) return;
    if (!r.stored && !simulate) unawaited(plan.saveReturnRoute(r));
    ahead.reset();
    session.begin(r, onAnnounce: (t) => _voice.say(t));
    noteCenter.startDrive(send: sendNotes && !simulate);
    unawaited(limitRanking.beginDrive());
    _follow = true;
    plan.showSteps = false;
    _awake.set(true);
    if (_me != null) {
      applyPosition(
        _me!,
        heading: _heading,
        speed: _speed,
        accuracy: _accuracy,
      );
    }
    if (simulate) {
      session.simulate(r, (p, h, s) {
        applyPosition(p, heading: h ?? _heading, speed: s, accuracy: 5);
      });
    } else {
      gps.subscribe(); // with navigation accuracy
    }
    _changed();
  }

  void stopNavigation() {
    noteCenter.endDrive();
    session.end();
    reporter.accidents.reset();
    gps.stopWatching();
    prefs.headUp = false;
    _voice.stop();
    unawaited(mic.disable(announce: false));
    _awake.set(false);
    gps.subscribe();
    _camera(CameraAction.north);
    plan.reset();
    _heading = null;
    search.clear();
    if (_me != null) _camera(CameraAction.jumpToMe, _me);
  }

  /// After arriving: normal GPS accuracy, screen may turn off, and the
  /// navigation ends by itself, in case "Beenden" is forgotten.
  void _handleArrival() {
    if (session.arrivalHandled) return;
    session.arrivalHandled = true;
    gps.stopWatching();
    _awake.set(false);
    if (session.simulation == null) gps.subscribe();
    session.arrive(arrivalTimeout, () {
      if (!_disposed && navigating) stopNavigation();
    });
  }

  bool get isDisposed => _disposed;
}
