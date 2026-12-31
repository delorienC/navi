import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/sign_camera.dart';
import '../services/sign_reader/camera_frame.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../services/sign_reader/sign_view.dart';
import '../texts_camera.dart';
import 'camera_entry.dart';
import 'camera_marks.dart';
import 'camera_notes.dart';
import 'camera_sight.dart';
import 'camera_tally.dart';
import 'camera_tuning.dart';
import 'navi_controller.dart';
import 'sign_sightings.dart';
import 'test_log.dart';
import 'voice_control.dart';
import 'works_gone.dart';

export 'camera_marks.dart' show SignMark;

/// Why the camera does not run although it is switched on.
enum CameraTrouble { denied, failed }

/// The camera for signs: while driving it looks for signs in the pictures of the back
/// camera, and what it has read is put in as if the driver had said it. Only a small picture of the sign
/// is kept until it is checked (SignPictures).
class CameraWatch extends ChangeNotifier {
  /// The one of the app; the screens read it.
  static CameraWatch instance = CameraWatch(PlatformSignCamera(), log: TestLog.instance);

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

  static const _focusKey = 'camera_focus';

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
  var _tally = CameraTally();
  final _tuning = CameraTuning();
  DateTime? _lookedAt, _allAt;
  final _sightings = SignSightings();
  late final _notes = CameraNotes(() => _disposed ? null : notifyListeners(), _now);
  late final _entry = CameraEntry(_noted, _sawAgain);
  late final _works = WorksGone(() => _c?.mic.tellSeen(CameraTexts.worksGone));
  late final _sight = CameraSight(() => _disposed ? null : notifyListeners(), _now);
  Timer? _wait;

  /// What the sign of the camera shows on the drive.
  CameraState get state => _sight.state;

  /// The camera has just seen what holds already, else null.
  Seen? get agrees => _sight.agrees;

  /// Why the camera sees poorly, null while it sees well; also while it is aligned.
  PoorSight? get poor => _sight.poor;

  /// What the card shows while the camera is aligned, null for no card.
  CameraNote? get note => _notes.note;

  /// The distance the lens is kept at, null: in the distance.
  double? _focus;
  bool _focusLoaded = false;

  CameraTrouble? trouble;
  bool _dismissed = false;

  /// The newest picture while the camera is being aligned.
  final preview = ValueNotifier<CameraFrame?>(null);

  /// The signs in it.
  final marks = ValueNotifier<List<SignMark>>(const []);

  CameraWatch(this._camera, {this._log, DateTime Function()? now}) : _now = now ?? DateTime.now;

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
    if (!hidden) _c?.tripInputs.dropOldPictures();
    notifyListeners();
  }

  /// The choice kept on the phone.
  void use(bool on) {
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
    final how = await _camera.start(ask: true, focus: await _keptFocus() ?? CameraTuning.far);
    if (_disposed) return;
    trouble = _troubleOf(how);
    if (!_wanted) await _camera.stop();
    _feed();
    notifyListeners();
  }

  /// Pictures for the page on which the camera is aligned.
  void align(bool on) {
    if (on == _aligning) return;
    _aligning = on;
    if (on) trouble = null;
    preview.value = null;
    marks.value = const [];
    _forget();
    _feed();
  }

  /// Whether the driver chose what is sharp.
  bool get focusChosen => _focus != null;

  Future<double?> _keptFocus() async {
    if (!_focusLoaded) {
      final kept = (await SharedPreferences.getInstance()).getDouble(_focusKey);
      if (!_focusLoaded) _focus = kept;
      _focusLoaded = true;
    }
    return _focus;
  }

  /// Makes the place [at] of the preview sharp, for all drives. False if it did not
  /// get sharp; then it is the distance.
  Future<bool> focusAt(Offset at) async {
    _focusing = true;
    final distance = await _camera.focusAt(at.dx.clamp(0, 1), at.dy.clamp(0, 1));
    _focusing = false;
    if (!_aligning) return true; // the page is closed: what was kept stays
    await _keepFocus(distance);
    return distance != null;
  }

  /// Sharp in the distance again.
  Future<void> focusBySelf() => _keepFocus(null);

  Future<void> _keepFocus(double? distance) async {
    _focusLoaded = true;
    _focus = distance;
    _tuning.start(distance);
    await _tune(_tuning.settings);
    if (!_disposed) notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    distance == null ? await prefs.remove(_focusKey) : await prefs.setDouble(_focusKey, distance);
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
      _dismissed = false;
      if (driving) trouble = null; // a new drive, a new try
      _forget();
    }
    if (_running && !_aligning && !_hidden) {
      _entry.drive(c);
      _works.drive(c);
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
    _tuning.start(await _keptFocus());
    final how = await _camera.start(ask: _aligning, focus: _tuning.settings.focus);
    _starting = false;
    if (!_wanted) return unawaited(_camera.stop());
    trouble = _troubleOf(how);
    _running = trouble == null;
    _missing = 0;
    _tally = CameraTally();
    _log?.add('camera', {'state': how.name});
    notifyListeners();
    if (_running) unawaited(_look(++_round));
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
    unawaited(_camera.stop());
    _log?.add('camera', {'state': why == null ? 'off' : 'failed', ..._tally.toJson()});
    if (!_disposed) notifyListeners();
  }

  /// What was seen so far does not count any more.
  void _forget() {
    _sightings.clear();
    _entry.clear();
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
    final view = await _camera.look(all: all);
    if (!_came(view, round) || view == null) return;
    _judge(view, all);
    final (:noticed, :read, :gone, :lost) = _sightings.add(
      view.looks,
      _now(),
      place: place,
      heading: heading,
      aside: view.aside,
      cut: (look) => view.cuts[look],
    );
    _tally.signs += noticed.length;
    _tally.lost += lost.length;
    if (!_aligning) {
      if (all && _tuning.judge(view) == null) _works.picture(place);
      _works.signs(read, lost);
      noticed.forEach(_sight.noticed);
      _sight.inView(_sightings.open, lost);
      gone.forEach(_entry.add);
      final c = _c;
      if (c != null) _entry.drive(c); // the car may be beside it by now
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

  void _noted(SignSighting sign, SeenAs how) => _log?.add('camera_sign', {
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
