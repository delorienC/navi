import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/navigation_engine.dart';
import 'camera_watch.dart';
import 'map_view.dart';
import 'note_center.dart';
import 'note_settings.dart';
import 'navi_controller.dart';
import 'voice_control.dart';
import 'voice_level.dart';

/// Plain hand-throughs of the controller to its parts (planner, search,
/// preferences, GPS). They live here to keep the controller short.
extension NaviControllerShortcuts on NaviController {
  NavigationEngine? get engine => session.engine;
  NavState? get nav => session.nav;
  bool get rerouting => session.rerouting;

  bool get navigating => session.active;
  double get along => session.along;

  /// A fix of the GPS; course and speed are trusted only as far as they can be.
  void applyFix(Position p) => applyPosition(
    LatLng(p.latitude, p.longitude),
    heading: (p.speed > 1.0 && p.heading >= 0) ? p.heading : null,
    speed: math.max(0, p.speed),
    accuracy: p.accuracy,
    time: p.timestamp,
  );

  void reopenSearch() => plan.reopenSearch();
  void submitSearch(String text) => plan.submitSearch(text);
  Future<void> selectPlace(Place p) => plan.selectPlace(p);
  Future<void> setDestinationAt(LatLng point) async {
    if (!navigating) await plan.setDestinationAt(point);
  }

  void closeDestination() => plan.closeDestination();
  Future<void> calculateRoute({bool fit = true}) => plan.calculateRoute(fit: fit);
  void selectRoute(int index) => plan.selectRoute(index);
  void setMode(TravelMode m) => plan.setMode(m);
  void toggleSteps() => plan.toggleSteps();
  int get selected => plan.selected;
  bool get routing => plan.routing;
  String? get routeError => plan.routeError;
  bool get showSteps => plan.showSteps;
  NoteSettings get noteSettings => noteCenter.settings;
  VoiceLevel get voiceLevel => prefs.voiceLevel;

  bool get gpsLost => gps.lost;
  bool get headUp => prefs.headUp;
  bool get headUpHintSeen => prefs.headUpHintSeen;
  bool get simulating => session.simulation != null;

  /// The destination is set but there is no network: Navi keeps trying.
  bool get waitingForNet => plan.waitingForNet;
  String? get netNote => plan.netNote;

  VoiceLevel toggleVoice() => prefs.toggleVoice();

  /// Says a warning (also at "only warnings").
  void warn(String text) => prefs.warn(text);
  void openHeadUp() => prefs.openHeadUp();
  void closeHeadUp() => prefs.closeHeadUp();
  void markHeadUpHintSeen() => prefs.markHeadUpHintSeen();

  Future<void> saveFavorite({required bool home}) async {
    final d = plan.dest;
    if (d != null) await search.saveFavorite(d, home: home);
  }

  /// The recent destinations and the saved way back. False if the way back
  /// could not be deleted.
  Future<bool> clearHistory() async {
    final way = plan.returns.clear(); // first: an answer may be on its way
    await search.clearHistory();
    return way;
  }

  Future<void> openLocationSettings() => gps.openSettings();

  Future<void> openAppSettings() => gps.openAppSettings();

  /// Whether the switch "send notes" can work: only on a real drive.
  bool get canSwitchNotes => NoteCenter.enabled && navigating && !simulating;

  /// Whether the notes of the running drive go to OpenStreetMap.
  bool get sendingNotes => noteCenter.sending;

  /// Switches sending for the running drive, at once. Returns how many
  /// waiting notes were dropped.
  int setSendingNotes(bool on) {
    return noteCenter.setSending(on, canSwitch: canSwitchNotes);
  }

  /// What of the driver's settings concerns the drive and not the map.
  void useView(MapViewSettings v) {
    ahead.caution.on = v.caution;
    mic.headsetAllowed = v.bluetoothMic;
    CameraWatch.instance.use(v.cameraTest, tellAll: v.allSigns);
    game.seeing = v.cameraTest;
    unawaited(tripInputs.train(v.training));
  }
}
