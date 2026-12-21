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
    } catch (_) {}
  }
}

/// Keeps the beep of the recogniser out of the car without ever swallowing
/// Navi's own voice: the sound is muted only for a moment around the start of
/// listening, never while the voice speaks, and released before it speaks.
class BeepGuard {
  final BeepMuter _muter;
  final bool Function() _speaking;
  final Duration muteFor;
  final Duration _poll;
  Timer? _release;
  bool _muted = false;
  bool _closed = false;

  BeepGuard(
    this._muter,
    this._speaking, {
    this.muteFor = const Duration(milliseconds: 400),
    Duration poll = const Duration(milliseconds: 200),
  }) : _poll = poll; // ignore: prefer_initializing_formals

  bool get muted => _muted;

  /// Runs [start] (which makes the recogniser beep) muted. Waits first while
  /// the voice speaks; false if [stop] came in the meantime.
  Future<bool> around(Future<void> Function() start) async {
    while (_speaking()) {
      if (_closed) return false;
      await Future<void>.delayed(_poll);
    }
    if (_closed) return false;
    _muted = true;
    await _muter.mute();
    try {
      await start();
    } finally {
      _release?.cancel();
      _release = Timer(muteFor, release);
    }
    return true;
  }

  /// Gives the sound back at once: when the voice is about to speak, or the
  /// listening ends.
  Future<void> release() async {
    _release?.cancel();
    if (!_muted) return;
    _muted = false;
    await _muter.unmute();
  }

  Future<void> close() async {
    _closed = true;
    await release();
  }

  void open() => _closed = false;
}
