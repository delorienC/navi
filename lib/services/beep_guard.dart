import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Mutes and releases the sounds the speech recogniser beeps on.
abstract class BeepMuter {
  Future<void> mute();
  Future<void> unmute();
}

/// Android only (a few lines of Kotlin in MainActivity); iOS does not beep, and
/// everywhere else nothing happens.
class PlatformBeepMuter implements BeepMuter {
  static const _channel = MethodChannel('navi/beep_mute');
  final bool _android =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> mute() => _call('mute');

  @override
  Future<void> unmute() => _call('unmute');

  Future<void> _call(String method) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {} // without the channel the recogniser just beeps
  }
}

/// Keeps the beeps of the recogniser out of the car: the start beep and the
/// "nothing heard" beep. Both play on the notification sound, so that stays
/// muted as long as the microphone listens. Navi's voice and music play on the
/// media sound, which is never touched. Listening never starts while the voice
/// speaks, so the recogniser does not hear Navi.
class BeepGuard {
  final BeepMuter _muter;
  final bool Function() _speaking;
  final Duration _poll;
  bool _muted = false;
  bool _closed = false;

  BeepGuard(
    this._muter,
    this._speaking, {
    Duration poll = const Duration(milliseconds: 200),
  }) : _poll = poll; // ignore: prefer_initializing_formals

  bool get muted => _muted;

  /// Runs [start] (which makes the recogniser beep) muted. Waits first while
  /// the voice speaks; false if [close] came in the meantime.
  Future<bool> around(Future<void> Function() start) async {
    while (_speaking()) {
      if (_closed) return false;
      await Future<void>.delayed(_poll);
    }
    if (_closed) return false;
    _muted = true;
    await _muter.mute(); // again after every start: the app may have paused
    await start();
    return true;
  }

  /// Gives the sound back when the microphone goes off.
  Future<void> close() async {
    _closed = true;
    if (!_muted) return;
    _muted = false;
    await _muter.unmute();
  }

  void open() => _closed = false;
}
