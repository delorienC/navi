import 'dart:async';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// How starting to listen ended.
enum ListenStart { ok, denied, unavailable }

/// Listens to the driver without end and hands over every finished sentence.
/// A fake replaces it in tests; the real one uses the speech recognition of
/// the phone (no account, no key).
abstract class SpeechListener {
  /// True if the microphone may be used already.
  Future<bool> hasPermission();

  /// Starts listening (asks for the permission if needed). [onSentence] gets
  /// every finished sentence, [onHearing] says whether sound is being
  /// recognised, [onFailure] comes when listening stops for good.
  Future<ListenStart> start({
    required void Function(String sentence) onSentence,
    required void Function(bool hearing) onHearing,
    required void Function() onFailure,
  });

  Future<void> stop();
}

/// The speech recognition of Android and iOS through the speech_to_text
/// package. It prefers recognition on the device (works without network); if
/// the phone has no offline German pack it falls back to the normal
/// recognition, which needs the network. Android ends every listening after a
/// pause, so it is started again at once; only final sentences are taken.
class PlatformSpeechListener implements SpeechListener {
  final SpeechToText _stt = SpeechToText();
  bool _active = false;
  bool _hearing = false;
  bool _onDevice = true;
  int _errors = 0;
  Timer? _restart;
  void Function(String)? _onSentence;
  void Function(bool)? _onHearing;
  void Function()? _onFailure;

  /// Listening that fails this many times in a row ends for good.
  static const maxErrors = 5;

  @override
  Future<bool> hasPermission() async {
    try {
      return await _stt.hasPermission;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ListenStart> start({
    required void Function(String sentence) onSentence,
    required void Function(bool hearing) onHearing,
    required void Function() onFailure,
  }) async {
    _onSentence = onSentence;
    _onHearing = onHearing;
    _onFailure = onFailure;
    bool ok;
    try {
      ok = await _stt.initialize(onStatus: _status, onError: _error);
    } catch (_) {
      return ListenStart.unavailable;
    }
    if (!ok) return await hasPermission() ? ListenStart.unavailable : ListenStart.denied;
    _active = true;
    _errors = 0;
    _onDevice = true;
    unawaited(_listen());
    return ListenStart.ok;
  }

  Future<void> _listen() async {
    if (!_active || _stt.isListening) return;
    try {
      await _stt.listen(
        onResult: (r) {
          _setHearing(r.recognizedWords.isNotEmpty && !r.finalResult);
          if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
            _errors = 0;
            _onSentence?.call(r.recognizedWords);
          }
        },
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(minutes: 5),
          pauseFor: const Duration(seconds: 3),
          localeId: 'de_DE',
          partialResults: true,
          cancelOnError: false,
          onDevice: _onDevice,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (_) {
      _failed();
    }
  }

  void _status(String status) {
    if (status == 'done' || status == 'notListening') {
      _setHearing(false);
      _scheduleRestart();
    }
  }

  void _error(SpeechRecognitionError e) {
    // No match and silence are normal while nobody talks.
    final quiet = e.errorMsg == 'error_no_match' || e.errorMsg == 'error_speech_timeout';
    if (quiet) {
      _scheduleRestart();
    } else {
      _failed();
    }
  }

  void _failed() {
    if (!_active) return;
    if (_onDevice) {
      _onDevice = false; // no offline pack: use the normal recognition
      _scheduleRestart();
      return;
    }
    if (++_errors >= maxErrors) {
      _active = false;
      _setHearing(false);
      _onFailure?.call();
      return;
    }
    _scheduleRestart();
  }

  void _scheduleRestart() {
    if (!_active) return;
    _restart?.cancel();
    _restart = Timer(const Duration(milliseconds: 400), _listen);
  }

  void _setHearing(bool value) {
    if (_hearing == value) return;
    _hearing = value;
    _onHearing?.call(value);
  }

  @override
  Future<void> stop() async {
    _active = false;
    _restart?.cancel();
    _setHearing(false);
    try {
      await _stt.cancel();
    } catch (_) {}
  }
}
