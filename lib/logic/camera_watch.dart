import 'dart:async';
import 'dart:isolate';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/sign_camera.dart';
import '../services/sign_reader/camera_frame.dart';
import '../services/sign_reader/sign_reader.dart';
import 'camera_notes.dart';
import 'navi_controller.dart';
import 'sign_sightings.dart';
import 'test_log.dart';

/// Why the camera test does not run although it is switched on.
enum CameraTrouble { denied, failed }

typedef ReadRings = Future<List<RingLook>> Function(CameraFrame frame);

/// A place in the picture that may be a sign, in shares of its width and height.
typedef SignMark = ({Rect at, DateTime seen});

/// The camera test: while driving it looks for speed limit signs in the pictures
/// of the back camera and tells what it saw. It is only a test: it reads the
/// limit in force to compare, and never sets one. No picture is kept.
class CameraWatch extends ChangeNotifier {
  /// The one of the app; the screens read it.
  static CameraWatch instance = CameraWatch(PlatformSignCamera(), log: TestLog.instance);

  /// The time from picture to picture; above [fast] (m/s) a sign is soon gone.
  static const slowly = Duration(milliseconds: 250), quickly = Duration(milliseconds: 125);
  static const fast = 14.0;

  /// Below this speed (m/s) the car stands: no new sign comes into view.
  static const moving = 1.4;

  /// While the camera is aligned the picture runs, small, and signs are looked for now and then.
  static const _flowing = Duration(milliseconds: 50), _lookEvery = Duration(milliseconds: 400);
  static const _previewStep = 3;

  /// A frame around a sign stays at least so long.
  static const markFor = Duration(seconds: 1);

  static const _focusKey = 'camera_focus';

  /// So many pictures in a row missing: something else has the camera.
  static const mostMissing = 40;

  final SignCamera _camera;
  final TestLog? _log;
  final ReadRings _read;
  final DateTime Function() _now;

  NaviController? _c;
  AppLifecycleListener? _lifecycle;
  bool _on = false, _aligning = false, _driving = false, _hidden = false;
  bool _starting = false, _running = false, _disposed = false;
  int _round = 0; // grows with every stop: an old loop ends
  int _missing = 0, _pictures = 0, _readingMs = 0, _rings = 0, _maybe = 0, _signs = 0;
  bool _reading = false;
  DateTime? _lookedAt;
  final _sightings = SignSightings();
  late final _notes = CameraNotes(() => _disposed ? null : notifyListeners(), _now);
  Timer? _wait;

  /// What the card shows now, null for no card.
  CameraNote? get note => _notes.note;

  /// The distance the lens is kept at, null: the camera focuses by itself.
  double? _focus;
  bool _focusLoaded = false;

  CameraTrouble? trouble;
  bool _dismissed = false;

  /// The newest picture while the camera is being aligned.
  final preview = ValueNotifier<CameraFrame?>(null);

  /// The signs in it.
  final marks = ValueNotifier<List<SignMark>>(const []);

  CameraWatch(this._camera, {this._log, ReadRings? read, DateTime Function()? now})
    : _read = read ?? _inBackground,
      _now = now ?? DateTime.now;

  static Future<List<RingLook>> _inBackground(CameraFrame frame) => Isolate.run(() => lookAtRings(frame));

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
    _sightings.clear();
    _notes.clear();
    _missing = 0;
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
    final how = await _camera.start(ask: true, focus: await _keptFocus());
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
    _notes.clear(forget: true);
    _sightings.clear();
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
  /// get sharp; then the camera focuses by itself.
  Future<bool> focusAt(Offset at) async {
    final distance = await _camera.focusAt(at.dx.clamp(0, 1), at.dy.clamp(0, 1));
    if (!_aligning) return true; // the page is closed: what was kept stays
    await _keepFocus(distance);
    return distance != null;
  }

  Future<void> focusBySelf() async {
    await _camera.focusBySelf();
    await _keepFocus(null);
  }

  Future<void> _keepFocus(double? distance) async {
    _focusLoaded = true;
    _focus = distance;
    if (!_disposed) notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    distance == null ? await prefs.remove(_focusKey) : await prefs.setDouble(_focusKey, distance);
  }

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
      _notes.clear(forget: true);
    }
    if (_aligning) notifyListeners(); // the page looks whether the car stands
    _wanted ? unawaited(_start()) : _stop();
  }

  Future<void> _start() async {
    if (_running || _starting || trouble != null) return;
    _starting = true;
    // Never a question on the road.
    final how = await _camera.start(ask: _aligning, focus: await _keptFocus());
    _starting = false;
    if (!_wanted) return unawaited(_camera.stop());
    trouble = _troubleOf(how);
    _running = trouble == null;
    _pictures = _readingMs = _missing = _rings = _maybe = _signs = 0;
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
    _notes.clear();
    trouble = why;
    _sightings.clear();
    marks.value = const [];
    unawaited(_camera.stop());
    _log?.add('camera', {
      'state': why == null ? 'off' : 'failed',
      'pictures': _pictures,
      if (_pictures > 0) 'ms': (_readingMs / _pictures).round(),
      'rings': _rings, // red and round
      'maybe': _maybe, // of them perhaps a limit
      'signs': _signs, // seen in more than one picture
    });
    if (!_disposed) notifyListeners();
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
        final frame = await _picture(round);
        if (frame != null) await _search(frame, round);
      }
      if (round != _round) return;
      final pause = (_aligning && !_hidden ? _flowing : (speed > fast ? quickly : slowly)) - _now().difference(began);
      final next = Completer<void>();
      _wait = Timer(pause.isNegative ? Duration.zero : pause, next.complete);
      await next.future;
    }
  }

  /// The running picture; signs are looked for beside it, so it does not stop.
  Future<void> _flow(int round) async {
    final small = await _picture(round, step: _previewStep);
    if (small != null && _aligning) preview.value = small;
    final last = _lookedAt;
    if (_reading || small == null || (last != null && _now().difference(last) < _lookEvery)) return;
    _lookedAt = _now();
    final frame = await _picture(round);
    if (frame != null) unawaited(_search(frame, round));
  }

  Future<CameraFrame?> _picture(int round, {int step = 1}) async {
    final frame = await _camera.frame(step: step);
    if (round != _round) return null;
    if (frame != null) {
      _missing = 0;
    } else if (!_hidden && ++_missing >= mostMissing) {
      _stop(CameraTrouble.failed);
    }
    return frame;
  }

  Future<void> _search(CameraFrame frame, int round) async {
    _reading = true;
    final place = _c?.me, watch = Stopwatch()..start();
    List<RingLook> looks;
    try {
      looks = await _read(frame);
    } catch (_) {
      looks = const []; // one picture that cannot be read: the next one comes
    }
    _reading = false;
    if (round != _round || _hidden) return;
    _pictures++;
    _readingMs += watch.elapsedMilliseconds;
    _rings += looks.length;
    _maybe += looks.where((l) => l.chance >= .5).length;
    final (:noticed, :read) = _sightings.add(looks, _now(), place: place);
    _signs += noticed.length;
    noticed.forEach(_notes.noticed);
    read.forEach(_tell);
    _notes.inView(_sightings.open);
    if (!_aligning) return;
    _mark(frame, looks);
    final kmh = _sightings.open.map((s) => s.kmh).nonNulls.firstOrNull;
    if (kmh != null) _notes.hold(kmh);
  }

  void _mark(CameraFrame f, List<RingLook> looks) {
    final now = _now();
    final fresh = [
      for (final (:ring, kmh: _, sure: _, :chance) in looks)
        if (chance >= .5)
          (
            at: Rect.fromLTRB(
              (ring.x - ring.radius) / f.width,
              (ring.y - ring.radius) / f.height,
              (ring.x + ring.radius) / f.width,
              (ring.y + ring.radius) / f.height,
            ),
            seen: now,
          ),
    ];
    marks.value = [
      ...fresh,
      for (final m in marks.value)
        if (now.difference(m.seen) < markFor && !fresh.any((n) => n.at.overlaps(m.at))) m,
    ];
  }

  void _tell(SignSighting sign) {
    if (!_notes.read(sign, () => _c?.me)) return;
    _log?.add('camera_limit', {
      'seen': sign.kmh,
      'known': _c?.limits.shownLimit,
      'score': double.parse(sign.score.toStringAsFixed(2)),
      'px': sign.last.ring.diameter,
      'pictures': sign.pictures,
      'late': _now().difference(sign.seenAt).inMilliseconds, // since it was last in view
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    _notes.clear();
    _lifecycle?.dispose();
    _c?.removeListener(_feed);
    preview.dispose();
    marks.dispose();
    super.dispose();
  }
}
