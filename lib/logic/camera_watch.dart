import 'dart:async';
import 'dart:isolate';

import 'package:flutter/widgets.dart';

import '../services/sign_camera.dart';
import '../services/sign_reader/camera_frame.dart';
import '../services/sign_reader/sign_reader.dart';
import 'camera_votes.dart';
import 'navi_controller.dart';
import 'test_log.dart';

/// Why the camera test does not run although it is switched on.
enum CameraTrouble { denied, failed }

typedef ReadLimits = Future<List<SeenLimit>> Function(CameraFrame frame);

/// The camera test: while driving it looks for speed limit signs in the pictures
/// of the back camera and tells what it saw. It is only a test: it reads the
/// limit in force to compare, and never sets one. No picture is kept.
class CameraWatch extends ChangeNotifier {
  /// The one of the app; the screens read it.
  static CameraWatch instance = CameraWatch(PlatformSignCamera(), log: TestLog.instance);

  /// The time from picture to picture; above [fast] (m/s) a sign is soon gone.
  static const slowly = Duration(milliseconds: 500), quickly = Duration(milliseconds: 333);
  static const fast = 14.0;

  /// Below this speed (m/s) the car stands: no new sign comes into view.
  static const moving = 1.4;

  static const showFor = Duration(seconds: 4), again = Duration(seconds: 30);

  /// So many pictures in a row missing: something else has the camera.
  static const mostMissing = 20;

  final SignCamera _camera;
  final TestLog? _log;
  final ReadLimits _read;
  final DateTime Function() _now;

  NaviController? _c;
  AppLifecycleListener? _lifecycle;
  bool _on = false, _aligning = false, _driving = false, _hidden = false;
  bool _starting = false, _running = false, _disposed = false;
  int _round = 0; // grows with every stop: an old loop ends
  int _missing = 0, _pictures = 0, _readingMs = 0;
  final _votes = CameraVotes();
  final _shownAt = <int, DateTime>{};
  Timer? _hide, _wait;

  /// The value on the card now, null for no card.
  int? seen;

  CameraTrouble? trouble;
  bool _dismissed = false;

  /// The newest picture while the camera is being aligned.
  final preview = ValueNotifier<CameraFrame?>(null);

  CameraWatch(this._camera, {this._log, ReadLimits? read, DateTime Function()? now})
    : _read = read ?? _inBackground,
      _now = now ?? DateTime.now;

  static Future<List<SeenLimit>> _inBackground(CameraFrame frame) => Isolate.run(() => readLimits(frame));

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
    _votes.clear();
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
    final how = await _camera.start(ask: true);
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
    _feed();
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
      _shownAt.clear();
    }
    if (_aligning) notifyListeners(); // the page looks whether the car stands
    _wanted ? unawaited(_start()) : _stop();
  }

  Future<void> _start() async {
    if (_running || _starting || trouble != null) return;
    _starting = true;
    // Never a question on the road.
    final how = await _camera.start(ask: _aligning);
    _starting = false;
    if (!_wanted) return unawaited(_camera.stop());
    trouble = _troubleOf(how);
    _running = trouble == null;
    _pictures = _readingMs = _missing = 0;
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
    _hide?.cancel();
    seen = null;
    trouble = why;
    _votes.clear();
    unawaited(_camera.stop());
    _log?.add('camera', {
      'state': why == null ? 'off' : 'failed',
      'pictures': _pictures,
      if (_pictures > 0) 'ms': (_readingMs / _pictures).round(),
    });
    if (!_disposed) notifyListeners();
  }

  /// One picture after the other, never two at once.
  Future<void> _look(int round) async {
    while (round == _round) {
      final speed = _c?.speed ?? 0, began = _now();
      if (_aligning || (!_hidden && speed >= moving)) await _one(round, speed);
      if (round != _round) return;
      final pause = (speed > fast ? quickly : slowly) - _now().difference(began);
      final next = Completer<void>();
      _wait = Timer(pause.isNegative ? Duration.zero : pause, next.complete);
      await next.future;
    }
  }

  Future<void> _one(int round, double speed) async {
    final frame = await _camera.frame();
    if (round != _round) return;
    if (frame == null) {
      if (!_hidden && ++_missing >= mostMissing) _stop(CameraTrouble.failed);
      return;
    }
    _missing = 0;
    if (_aligning) preview.value = frame;
    final watch = Stopwatch()..start();
    List<SeenLimit> limits;
    try {
      limits = await _read(frame);
    } catch (_) {
      limits = const []; // one picture that cannot be read: the next one comes
    }
    if (round != _round) return;
    _pictures++;
    _readingMs += watch.elapsedMilliseconds;
    for (final limit in _votes.add(limits, speed: speed)) {
      _saw(limit);
    }
  }

  void _saw(SeenLimit limit) {
    final now = _now(), last = _shownAt[limit.kmh];
    if (last != null && now.difference(last) < again) return;
    _shownAt[limit.kmh] = now;
    _log?.add('camera_limit', {
      'seen': limit.kmh,
      'known': _c?.limits.shownLimit,
      'score': double.parse(limit.score.toStringAsFixed(2)),
      'px': limit.diameter,
    });
    seen = limit.kmh;
    _hide?.cancel();
    _hide = Timer(showFor, () {
      seen = null;
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    _hide?.cancel();
    _lifecycle?.dispose();
    _c?.removeListener(_feed);
    preview.dispose();
    super.dispose();
  }
}
