part of 'camera_watch.dart';

/// What became of the signs, and whether the phone is quick enough for them.
extension _Pace on CameraWatch {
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

  /// Starts the camera anew if the phone has become slow at reading its pictures.
  void _keepPace(SignView view) {
    // Another word in the banner goes first.
    if (_slowToTell && (_c?.mic.tellAim(CameraTexts.slow) ?? true)) _slowToTell = false;
    final mean = _pace.mean, step = _pace.picture(view.ms, _now());
    if (step == null) return;
    _log?.add('camera_slow', {
      'ms': mean,
      // Much less than the time: other work kept the phone busy. The same: it ran slowly.
      'cpu': ?view.cpu,
      'heat': ?view.heat,
      'saver': ?view.saver,
    });
    if (step == PaceStep.restartAndTell) _slowToTell = true;
    unawaited(_restart());
  }

  /// The pictures missing meanwhile are few; what was seen so far still counts.
  Future<void> _restart() async {
    if (_starting) return;
    final round = _round;
    _starting = true;
    await _camera.stop();
    final how = await _camera.start(focus: _tuning.settings.focus);
    _starting = false;
    if (!_wanted || round != _round) {
      if (!_running) await _camera.stop();
      return;
    }
    _missing = 0;
    if (how != CameraStart.on) return _stop(CameraWatch._troubleOf(how));
    unawaited(_tune(_tuning.settings));
  }
}
