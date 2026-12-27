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
import 'game/sign_game.dart';
import 'voice_control.dart';
import 'way_watch.dart';
import 'note_center.dart';
import 'note_settings.dart';
import 'drive_prefs.dart';
import 'parking_ways.dart';
import 'place_search.dart';
import 'reporter_host.dart';
import 'rerouter.dart';
import '../services/offline_router.dart';
import 'road_reports.dart';
import 'road_reporter.dart';
import 'gps_tracker.dart';
import 'limit_ranking.dart';
import 'free_drive_control.dart';
import 'navigation_session.dart';
import 'side_road_watch.dart';
import 'speed_watch.dart';
import 'traffic_watch.dart';
import 'trip_inputs.dart';
import 'trip_review.dart';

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

  void Function(CameraRequest request)? onCamera; // the screen moves the camera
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
       _router = router ?? RoutingService(localRouter: OfflineRouter.onDevice()),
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
    ahead = AheadWatch(
      echo: EchoGuard(_now, _voice),
      say: prefs.warn,
      level: () => prefs.voiceLevel,
      busy: () => _voice.speaking,
    );
    mic = VoiceControl(listener: _speech, actions: DriveActions(this), say: prefs.warn, now: _now, echo: ahead.echo)
      ..addListener(_changed);
    search = PlaceSearch(_geocoder, _storage, () => _me ?? mapCenter?.call())..addListener(_changed);
    this.traffic = TrafficWatch(traffic ?? TrafficService(), _onTrafficChanged, now: _now);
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
      say: _voice.say,
      warn: prefs.warn,
      onFresh: (r) => navigating ? goOn(r.first) : null,
    );
    reporter = RoadReporter(
      exits: ExitService(overpass ??= OverpassService.onDisk()),
      say: ahead.warn,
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
      onOwnSet: (at, own, map, win) => noteCenter.ownLimitSet(at, own, map, win),
      onOwnCleared: () => noteCenter.ownLimitCleared(),
      onReplaced: (kmh) {
        noteCenter.limitReplaced(kmh);
        mic.replacedNotice(kmh);
      },
    );
    sideRoads = SideRoadWatch(overpass, _changed);
    way = WayWatch(overpass, _changed);
    free = FreeDriveControl(
      limits,
      _now,
      _changed,
      (on) {
        _awake.set(on);
        ahead.reset();
        session.infos.reset();
      },
      () => game.endTrip(),
      () => game.onTripEnd?.call(),
    ); // parked: ask to check, also again
    session = NavigationSession(
      rerouter: _rerouter,
      plan: plan,
      limits: limits,
      traffic: this.traffic,
      reports: () => reports,
      say: _voice.say,
      blocked: (r) => reporter.tellIfBlocked(r),
      changed: _changed,
      disposed: () => _disposed,
      where: () => (me: _me, heading: _heading, accuracy: _accuracy, speed: _speed),
    );
    tripInputs = TripInputs(storage: _storage, now: _now)..addListener(_changed);
    TripReview(this).listen();
    unawaited(limits.loadMarks());
  }

  LatLng? Function()? mapCenter; // for searching while no position is known
  bool _disposed = false;

  LatLng? _me;
  double? _heading;
  double _speed = 0;
  double _accuracy = 20;
  bool _follow = true;

  late final PlaceSearch search;
  late final GpsTracker gps;
  late final Rerouter _rerouter;

  late final SpeedWatch limits;
  late final SideRoadWatch sideRoads;
  late final WayWatch way; // what stands on it concerns the driver
  late final FreeDriveControl free;
  late final TrafficWatch traffic;
  late final RoadReporter reporter;
  RoadReports get reports => reporter.reports;
  late final NoteCenter noteCenter;
  final limitRanking = LimitRanking();
  late final DrivePrefs prefs;
  Future<void> setNoteSettings(NoteSettings s) => noteCenter.setSettings(s).then((_) => _changed());

  late final AheadWatch ahead;
  late final VoiceControl mic;
  late final TripInputs tripInputs; // to check after the drive
  /// Signs by voice, for points.
  late final SignGame game = TripReview(this).hook(SignGame(storage: _storage, now: _now, say: _voice.say)..load());
  void _onReportsChanged() {
    if (navigating) noteCenter.reportsChanged(reports.all);
    _changed();
  }

  late final DestinationPlanner plan;
  late final NavigationSession session;
  late final parkWays = ParkingWays(this)..addListener(_changed);

  LatLng? get me => _me;
  double? get heading => _heading;
  double get speed => _speed;
  double get accuracy => _accuracy;
  LocationAccess? get access => gps.access;
  bool get follow => _follow;

  Place? get dest => plan.dest;
  TravelMode get mode => plan.mode;
  List<RouteResult> get routes => plan.routes;
  RouteResult? get route => plan.route;

  bool get navigating => session.active;
  double get along => session.along;

  NavigationEngine? get engine => session.engine;
  NavState? get nav => session.nav;
  bool get rerouting => session.rerouting;
  bool get rerouteFailed => _rerouter.failed; // the old route stays

  void say(String text) => _voice.say(text);
  void _changed() => _disposed ? null : notifyListeners();

  void _onTrafficChanged() {
    if (navigating && !session.arrivalHandled) {
      for (final _ in traffic.takeNewClosures(along)) {
        _voice.warn(Texts.closureAnnouncement);
      }
      unawaited(reporter.accidents.check(traffic.ahead(along, withDismissed: true)));
      reporter.jams.check(traffic);
    }
    _changed();
  }

  void _camera(CameraAction action, [LatLng? point]) => onCamera?.call(CameraRequest(action, point));

  @override
  void dispose() {
    _disposed = true;
    gps.dispose();
    session
      ..halt()
      ..infos.dispose();
    search.dispose();
    plan.dispose();
    parkWays.dispose();
    noteCenter.dispose();
    _voice.stop();
    _awake.set(false);
    limits.dispose();
    game.dispose();
    traffic.clear();
    mic.dispose();
    tripInputs.dispose();
    super.dispose();
  }

  Future<void> loadStored() async {
    unawaited(reports.load());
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
  void applyPosition(LatLng pos, {double? heading, double speed = 0, double accuracy = 10, DateTime? time}) {
    final first = _me == null;
    _me = pos;
    _speed = speed;
    _accuracy = accuracy;
    if (heading != null) _heading = heading;
    gps.watch();

    final engine = session.engine;
    reporter.works.feed(pos, route: engine?.route, along: along, speedMs: speed, wayId: limits.wayId(pos, heading));
    if (engine != null) {
      final st = engine.update(pos, accuracy: accuracy, speed: speed, heading: heading, time: time);
      session.moved(st, pos);
      // On the route the arrow and the map follow the road: steadier than
      // the GPS course, which some phones send as 0 (north) when unsure.
      if (!st.offRoute && !st.beside) _heading = st.routeBearing;
      if (!st.offRoute) _rerouter.reset();
      limits.onRouteState(offRoute: st.offRoute);
      limits.update(pos, heading, speed, along: along);
      if (!st.arrived) ahead.feed(this);
      sideRoads.drive(this);
      reporter.dropPassed(engine.route, along);
      if (!parkWays.drive(st, heading)) {
        if (engine.needsReroute) session.reroute();
        if (st.arrived) _handleArrival();
      }
    } else {
      free.feed(pos, heading, speed, car: mode.motor, time: time);
      if (free.active) ahead.feedFree(this);
      parkWays.offer(speed);
      if (first && plan.dest != null && plan.routes.isEmpty && !plan.routing) plan.calculateRoute();
    }

    way.feed(this);
    game.drive(this);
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
    _me == null ? startLocation() : _camera(CameraAction.follow);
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
    if (!r.stored && !simulate && dest != null) unawaited(plan.saveReturnRoute(r));
    ahead.reset();
    free.navigationStarted();
    session.begin(r, onAnnounce: (t) => _voice.say(t));
    noteCenter.startDrive(send: sendNotes && !simulate);
    unawaited(limitRanking.beginDrive());
    _follow = true;
    plan.showSteps = false;
    _awake.set(true);
    if (_me != null) applyPosition(_me!, heading: _heading, speed: _speed, accuracy: _accuracy);
    if (simulate) {
      session.simulate(r, (p, h, s) {
        applyPosition(p, heading: h ?? _heading, speed: s, accuracy: 5);
      });
    } else {
      gps.subscribe(); // with navigation accuracy
    }
    _changed();
  }

  /// The navigation goes on along [r], also after arriving (to a car park).
  void goOn(RouteResult r) {
    final again = session.arrivalHandled;
    session.adoptSingle(r);
    if (again) _awake.set(true);
    if (again && session.simulation == null) gps.subscribe();
  }

  void stopNavigation() {
    parkWays.clear();
    noteCenter.endDrive();
    free.navigationEnded();
    session.end();
    sideRoads.clear();
    reporter.resetTraffic();
    gps.stopWatching();
    prefs.headUp = false;
    _voice.stop();
    unawaited(mic.disable(announce: false));
    game.endTrip();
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
