import 'dart:async';

import 'package:flutter/widgets.dart';

import '../services/sign_camera.dart';
import '../services/sign_reader/camera_frame.dart';
import '../services/sign_reader/sign_arch.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../services/sign_reader/sign_view.dart';
import '../texts_camera.dart';
import 'camera_aim.dart';
import 'camera_entry.dart';
import 'camera_marks.dart';
import 'camera_notes.dart';
import 'camera_pose.dart';
import 'camera_sight.dart';
import 'camera_tally.dart';
import 'camera_told.dart';
import 'camera_tuning.dart';
import 'game/sign_game.dart';
import 'navi_controller.dart';
import 'sign_sightings.dart';
import 'test_log.dart';
import 'voice_control.dart';
import 'works_gone.dart';

export 'camera_marks.dart' show SignMark;
export 'camera_pose.dart' show AimState;

part 'camera_watch_align.dart';

/// Why the camera does not run although it is switched on.
enum CameraTrouble { denied, failed }

/// The camera for signs: while driving it looks for signs in the pictures of the back
/// camera, and what it has read is put in as if the driver had said it. Only a small picture of the sign
/// is kept until it is checked (SignPictures).
class CameraWatch extends ChangeNotifier {
  /// The one of the app; the screens read it.
  static CameraWatch instance = CameraWatch(PlatformSignCamera(), log: TestLog.instance, pose: CameraPose.device());

  /// The time from picture to picture; above [fast] (m/s) a sign is soon gone.
  static const slowly = Duration(milliseconds: 250), quickly = Duration(milliseconds: 125);
  static const fast = 14.0;

  /// After each picture the phone rests at least this share of the time it took.
  static const rest = .5;

  /// Limits are looked for in every picture, all other signs so often: that takes longer.
  static const allEvery = Duration(milliseconds: 400);

  /// Below this speed (m/s) the car stands: no new sign comes into view.
  static const moving = 1.4;

  /// While the camera is aligned the picture runs, small, and signs are looked for now and
  /// then: the picture stops for as long as that takes.
  static const _flowing = Duration(milliseconds: 50), _lookEvery = Duration(milliseconds: 600);
  static const _previewStep = 3;

  /// A frame around a sign stays at least so long.
  static const markFor = Duration(seconds: 1);

  /// So many pictures in a row missing: something else has the camera.
  static const mostMissing = 40;

  final SignCamera _camera;
  final TestLog? _log;
  final DateTime Function() _now;

  NaviController? _c;
  AppLifecycleListener? _lifecycle;
  bool _on = false, _aligning = false, _driving = false, _hidden = false, _stood = true;
  bool _starting = false, _running = false, _disposed = false;
  int _round = 0; // grows with every stop: an old loop ends
  int _missing = 0;
  bool _focusing = false;
  int _choices = 0; // grows with each: an older one does not undo it
  var _tally = CameraTally();
  final _tuning = CameraTuning();
  DateTime? _lookedAt, _allAt;
  final _sightings = SignSightings();
  late final _notes = CameraNotes(_changed, _now);
  late final _entry = CameraEntry(_noted, _sawAgain);
  late final _works = WorksGone(() => _c?.mic.tellSeen(CameraTexts.worksGone));
  late final _told = CameraTold(_now, (text, what, {required known}) => _c?.mic.tellRead(text, what, known: known));
  late final _sight = CameraSight(_changed, _now);
  Timer? _wait;

  /// What the sign of the camera shows on the drive.
  CameraState get state => _sight.state;

  /// The camera has just seen what holds already, else null.
  Seen? get agrees => _sight.agrees;

  /// Why the camera sees poorly, null while it sees well; also while it is aligned.
  PoorSight? get poor => _sight.poor;

  /// What the card shows while the camera is aligned, null for no card.
  CameraNote? get note => _notes.note;

  final _aim = CameraAim();

  /// How the last picture of the camera lay, in degrees.
  int _rotation = 0;
  double _wide = 0, _high = 0; // of an upright picture

  final CameraPose _pose;
  Object? _fixed; // the last place: a new one is a new fix
  AimState? _aimWas;
  DateTime? _aimSince;
  bool _aimTold = false;

  /// So long the arch does not fit before the driver is told.
  static const troubleFor = Duration(seconds: 30);

  CameraTrouble? trouble;
  bool _dismissed = false;

  /// The newest picture while the camera is being aligned.
  final preview = ValueNotifier<CameraFrame?>(null);

  /// The signs in it.
  final marks = ValueNotifier<List<SignMark>>(const []);

  CameraWatch(this._camera, {this._log, DateTime Function()? now, CameraPose? pose})
    : _now = now ?? DateTime.now,
      _pose = pose ?? CameraPose.blind(now ?? DateTime.now);

  /// False on a phone without this test.
  bool get available => _camera.available;
  bool get on => _on;

  /// The camera is running and Navi is on the screen.
  bool get running => _running && !_hidden;

  /// The reason to show on the drive; a tap takes it away for this drive.
  CameraTrouble? get shownTrouble => _on && _driving && !_dismissed ? trouble : null;

  /// The camera may only be aligned while the car stands.
  bool get standing => (_c?.speed ?? 0) < moving;

  void attach(NaviController c) {
    _c?.removeListener(_feed);
    _lifecycle?.dispose();
    _c = c..addListener(_feed);
    _lifecycle = AppLifecycleListener(onHide: () => _setHidden(true), onShow: () => _setHidden(false));
  }

  void _setHidden(bool hidden) {
    _hidden = hidden;
    _forget();
    _missing = 0;
    if (!hidden) _c?.tripInputs.dropOld();
    if (_running) hidden ? _pose.stop() : unawaited(_pose.start());
    notifyListeners();
  }

  /// The choices kept on the phone. [tellAll]: also of signs that are known already.
  void use(bool on, {bool tellAll = false}) {
    _told.on = tellAll;
    if (on == _on) return;
    _on = on;
    trouble = null;
    _feed();
    notifyListeners();
  }

  /// The driver tapped the switch: the phone asks for the camera now, not on
  /// the road.
  Future<void> switchTo(bool on) async {
    use(on);
    if (!on || _running || _starting) return;
    await _aim.load();
    final how = await _camera.start(ask: true, focus: _aim.focus ?? CameraTuning.far);
    if (_disposed) return;
    trouble = _troubleOf(how);
    if (!_wanted) await _camera.stop();
    _feed();
    notifyListeners();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _tune(CameraSettings s) => _camera.tune(nanos: s.nanos, iso: s.iso, focus: s.focus);

  void dismissTrouble() {
    _dismissed = true;
    notifyListeners();
  }

  bool get _wanted => _on && (_driving || _aligning) && !_disposed;

  void _feed() {
    final c = _c;
    if (c == null || c.isDisposed) return _stop();
    final arrived = c.navigating && (c.nav?.arrived ?? false);
    final driving = (c.navigating || c.free.active) && !arrived && !c.simulating;
    if (driving != _driving) {
      _driving = driving;
      _dismissed = _aimTold = false;
      if (driving) trouble = null; // a new drive, a new try
      _forget();
    }
    if (_running && !_aligning && !_hidden) {
      _entry.drive(c);
      _works.drive(c);
      _showComing();
    }
    if (_running) {
      if (!c.simulating && !identical(c.me, _fixed)) _pose.speed(c.speed, c.heading);
      _fixed = c.me;
      _tellAim(c);
    }
    // The page and the sheet look whether the car stands.
    if (_aligning || standing != _stood) notifyListeners();
    _stood = standing;
    _wanted ? unawaited(_start()) : _stop();
  }

  Future<void> _start() async {
    if (_running || _starting || trouble != null) return;
    _starting = true;
    // Never a question on the road.
    await _aim.load();
    _tuning.start(_aim.focus);
    final how = await _camera.start(ask: _aligning, focus: _tuning.settings.focus);
    _starting = false;
    if (!_wanted) return unawaited(_camera.stop());
    trouble = _troubleOf(how);
    _running = trouble == null;
    _missing = 0;
    _tally = CameraTally();
    _log?.add('camera', {'state': how.name});
    notifyListeners();
    if (!_running) return;
    unawaited(_pose.start());
    unawaited(_look(++_round));
  }

  static CameraTrouble? _troubleOf(CameraStart how) => switch (how) {
    CameraStart.on => null,
    CameraStart.denied => CameraTrouble.denied,
    CameraStart.failed => CameraTrouble.failed,
  };

  void _stop([CameraTrouble? why]) {
    if (!_running) return;
    _running = false;
    _round++;
    _wait?.cancel();
    trouble = why;
    _forget();
    marks.value = const [];
    _pose.stop();
    unawaited(_camera.stop());
    _log?.add('camera', {'state': why == null ? 'off' : 'failed', ..._tally.toJson(), 'level': _pose.level.toJson()});
    if (!_disposed) notifyListeners();
  }

  /// The list shows what was read before the car is beside it.
  void _showComing() => _c?.game.inSight = _entry.coming(_sightings.open);

  /// What was seen so far does not count any more.
  void _forget() {
    _sightings.clear();
    _entry.clear();
    if (_c case final c? when !c.isDisposed) c.game.inSight = const [];
    _works.clear();
    _notes.clear();
    _sight.clear();
  }

  /// One picture after the other, never two at once.
  Future<void> _look(int round) async {
    while (round == _round) {
      final speed = _c?.speed ?? 0, began = _now();
      if (_hidden) {
        // The camera is off.
      } else if (_aligning) {
        await _flow(round);
      } else if (speed >= moving) {
        await _search(round);
      }
      if (round != _round) return;
      final took = _now().difference(began), least = took * rest;
      final left = (_aligning && !_hidden ? _flowing : (speed > fast ? quickly : slowly)) - took;
      final next = Completer<void>();
      _wait = Timer(left > least ? left : least, next.complete);
      await next.future;
    }
  }

  /// The running picture, and now and then the signs in it.
  Future<void> _flow(int round) async {
    final small = await _camera.frame(step: _previewStep);
    if (!_came(small, round)) return;
    if (small != null) _sized(small.width, small.height, small.rotation);
    if (_aligning) preview.value = small;
    final last = _lookedAt;
    if (last != null && _now().difference(last) < _lookEvery) return;
    _lookedAt = _now();
    await _search(round);
  }

  /// Whether the camera gave a [picture] and it still counts.
  bool _came(Object? picture, int round) {
    if (round != _round) return false;
    if (picture != null) {
      _missing = 0;
    } else if (!_hidden && ++_missing >= mostMissing) {
      _stop(CameraTrouble.failed);
    }
    return picture != null && !_hidden;
  }

  Future<void> _search(int round) async {
    final place = _c?.me, heading = _c?.heading;
    final last = _allAt, all = last == null || _now().difference(last) >= allEvery;
    if (all) _allAt = _now();
    final view = await _camera.look(all: all, end: roadEnd);
    if (!_came(view, round) || view == null) return;
    _sized(view.width, view.height, view.rotation);
    _judge(view, all);
    final (:noticed, :read, :gone, :lost) = _sightings.add(
      view.looks,
      _now(),
      place: place,
      heading: heading,
      aside: view.aside,
      cut: (look) => view.cuts[look],
      photo: view.photoOf,
    );
    _tally.signs += noticed.length;
    _tally.lost += lost.length;
    if (!_aligning) {
      if (all && _tuning.judge(view) == null) _works.picture(place);
      _works.signs(read, lost);
      noticed.forEach(_sight.noticed);
      _sight.inView(_sightings.open, lost);
      for (final s in gone) {
        _entry.add(s..photo = _camera.photo(s.photoId));
      }
      final c = _c;
      if (c != null) _entry.drive(c); // the car may be beside it by now
      _showComing();
      return;
    }
    noticed.forEach(_notes.noticed);
    _notes.inView(_sightings.open);
    marks.value = marksOf(view, marks.value, _now(), markFor);
    final what = _sightings.open.map((s) => s.what).nonNulls.firstOrNull;
    if (what != null) _notes.hold(what);
  }

  /// How good the picture is, and whether the camera shall take the next ones otherwise.
  void _judge(SignView view, bool all) {
    final how = _tuning.judge(view);
    _tally.add(view, all: all, how: how);
    _sight.picture(how);
    if (_focusing) return;
    final next = _tuning.next(view, _now(), chosen: focusChosen, staysBlurred: poor == PoorSight.blurred);
    if (next != null) unawaited(_tune(next));
  }

  void _noted(SignSighting sign, SeenAs how) {
    _told.noted(sign, how);
    _log?.add('camera_sign', {
      'seen': sign.what!.kmh ?? sign.what!.sign!.name,
      'as': how.name,
      if (sign.plate case (:final kind, :final value)?) 'plate': '${kind.name} $value',
      'known': _c?.limits.shownLimit,
      'score': double.parse(sign.score.toStringAsFixed(2)),
      'px': sign.last.ring.diameter,
      'pictures': sign.pictures,
      'aside': sign.aside.round(),
      'wide': double.parse(sign.last.wide.toStringAsFixed(2)),
      'late': _now().difference(sign.seenAt).inMilliseconds, // since it was last in view
    });
  }

  void _sawAgain(Seen what) {
    if (!_disposed && _running) _sight.sawAgain(what);
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    _forget();
    _lifecycle?.dispose();
    _c?.removeListener(_feed);
    preview.dispose();
    marks.dispose();
    super.dispose();
  }
}
