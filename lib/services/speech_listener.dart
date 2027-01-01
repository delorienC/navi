import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../logic/hearing_gate.dart';
import '../logic/listen_backoff.dart';
import '../logic/listen_choice.dart';
import '../logic/listen_health.dart';
import '../logic/listen_turn.dart';
import '../logic/sentence_collector.dart';
import '../logic/test_log.dart';
import '../logic/voice_command.dart';
import 'beep_guard.dart';
import 'headset_mic.dart';
import 'voice_service.dart';

/// How starting to listen ended.
enum ListenStart { ok, denied, unavailable }

/// Listens to the driver without end and hands over every finished sentence.
/// A fake replaces it in tests; the real one uses the speech recognition of
/// the phone (no account, no key).
abstract class SpeechListener {
  /// True if the microphone may be used already.
  Future<bool> hasPermission();

  /// Starts listening (asks for the permission if needed). [onSentence] gets
  /// every finished sentence (with what else the recogniser thought it heard), [onHearing] says whether sound is being
  /// recognised, [onFailure] comes when listening stops for good.
  Future<ListenStart> start({
    required void Function(String sentence, {List<String> alternates}) onSentence,
    required void Function(bool hearing) onHearing,
    required void Function() onFailure,
  });

  Future<void> stop();

  /// Told when the microphone turns out to be deaf although it is on, with the
  /// error of the phone, and null when it hears again.
  abstract void Function(MicTrouble? trouble, String error)? onTrouble;

  /// True while a Bluetooth headset is the microphone.
  ValueListenable<bool> get headset;

  /// Hear through a connected Bluetooth headset or hands-free kit? The driver's
  /// choice; works at once, also while the microphone is on.
  set headsetAllowed(bool on);
}

/// The speech recognition of Android and iOS through the speech_to_text
/// package. It uses the normal recognition of the phone (through the network)
/// and, in a dead spot, the one on the device. Android ends every listening after a
/// pause, so it is started again at once; only final sentences are taken.
class PlatformSpeechListener implements SpeechListener {
  final SpeechToText _stt;
  final ListenBackoff _backoff = ListenBackoff();
  final ListenTurn _turn;
  final SentenceCollector _sentences = SentenceCollector();
  final HearingGate _gate = HearingGate();
  Timer? _settle;
  final BeepGuard _beep;
  final HeadsetMic _headset;
  @override
  ValueListenable<bool> get headset => _headset.used;
  bool _headsetAllowed = false;
  @override
  set headsetAllowed(bool on) {
    if (on == _headsetAllowed) return;
    _headsetAllowed = on;
    if (_active) unawaited(on ? _headset.use() : _headset.release());
  }

  bool _active = false;
  bool _hearing = false;
  final ListenChoice _choice = ListenChoice();
  Timer? _restart;
  Timer? _watch;
  final _health = ListenHealth();
  MicTrouble? _told;
  @override
  void Function(MicTrouble? trouble, String error)? onTrouble;

  /// Longer than one listening can last: then the recogniser hangs.
  static const hangsAfter = Duration(seconds: 75);
  void Function(String, {List<String> alternates})? _onSentence;
  List<String> _alternates = const [];
  void Function(bool)? _onHearing;
  void Function()? _onFailure;

  /// [voice]: listening never starts while it speaks.
  PlatformSpeechListener({
    VoiceService? voice,
    BeepMuter? muter,
    HeadsetMic? headset,
    SpeechToText? recogniser,
    DateTime Function()? now,
  }) : _headset = headset ?? PlatformHeadsetMic(),
       _stt = recogniser ?? SpeechToText(),
       _turn = ListenTurn(now: now),
       _beep = BeepGuard(muter ?? PlatformBeepMuter(), () => voice?.speaking ?? false) {
    _headset.used.addListener(() => _trace('headset', {'used': _headset.used.value}));
  }

  @override
  Future<bool> hasPermission() async {
    try {
      return await _stt.hasPermission;
    } catch (_) {
      // unknown counts as not allowed
      return false;
    }
  }

  @override
  Future<ListenStart> start({
    required void Function(String sentence, {List<String> alternates}) onSentence,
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
      // the caller tells that there is no recogniser
      return ListenStart.unavailable;
    }
    if (!ok) {
      return await hasPermission() ? ListenStart.unavailable : ListenStart.denied;
    }
    _active = true;
    _beep.open();
    if (_headsetAllowed) unawaited(_headset.use());
    _backoff.reset();
    _choice.reset();
    _health.worked();
    _told = null;
    unawaited(_listen());
    return ListenStart.ok;
  }

  /// For the test mode: the gaps between two listenings show what was missed.
  void _trace(String event, Map<String, Object?> data) =>
      TestLog.instance.add(event, {...data, 'phone': _choice.onDevice});

  Future<void> _listen() async {
    if (!_active) return;
    if (_stt.isListening) return _scheduleRestart(const Duration(seconds: 2)); // never give up on it
    _choice.begins();
    final clears = _turn.begins();
    _watch?.cancel();
    _watch = Timer(hangsAfter, _unhang);
    try {
      await _beep.around(
        () => _stt.listen(
          onResult: (r) {
            _alternates = [for (final a in r.alternates) a.recognizedWords];
            _trace('words', {'text': r.recognizedWords, 'final': r.finalResult});
            if (r.finalResult) _answered();
            if (r.recognizedWords.isNotEmpty) {
              _turn.heard();
              _choice.heard();
              _worked();
            }
            _setHearing(_gate.heard(r.recognizedWords.trim(), isFinal: r.finalResult));
            _settle?.cancel();
            final sentence = _sentences.result(r.recognizedWords, isFinal: r.finalResult);
            if (sentence != null) {
              _deliver(sentence);
            } else if (!r.finalResult) {
              _settle = Timer(SentenceCollector.settleAfter, _settled);
            }
          },
          onSoundLevelChange: _level,
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(seconds: 60),
            pauseFor: ListenBackoff.pauseFor,
            localeId: 'de_DE',
            partialResults: true,
            cancelOnError: false,
            onDevice: _choice.onDevice,
            listenMode: ListenMode.confirmation, // short commands: ends after each
          ),
        ),
      );
      // A stuck recogniser only lets go of what it does when a start is taken back.
      if (clears && _active) await _stt.cancel();
    } catch (_) {
      // _failed tells the driver
      _failed();
    }
  }

  /// For the test mode: how loud it got, to see whether the driver was too far away.
  double? _loudest;
  void _level(double level) => _loudest = level > (_loudest ?? level) ? level : _loudest ?? level;

  void _status(String status) {
    _trace('mic', {'status': status, if (status == 'done') 'loudest': _loudest});
    if (status == 'done') _loudest = null;
    if (status == 'done' || status == 'notListening') {
      _setHearing(false);
      _settle?.cancel();
      _deliver(_sentences.ended());
      _gate.reset();
      _scheduleRestart(_turn.pause(ListenBackoff.afterNormalEnd));
    }
  }

  /// The final result: if the listening is over already, the next may begin.
  void _answered() {
    _turn.answered();
    if (!_stt.isListening) _scheduleRestart(ListenBackoff.afterNormalEnd);
  }

  Future<void> _unhang() async {
    if (!_active) return;
    _trace('mic', {'status': 'hangs'});
    try {
      await _stt.cancel();
    } catch (_) {} // it hangs already: the next start is tried all the same
    _failed('error_hangs');
  }

  void _worked() {
    _health.worked();
    _tell();
  }

  void _tell() {
    final now = _health.trouble;
    if (now == _told) return;
    _told = now;
    onTrouble?.call(now, _health.lastError);
  }

  void _settled() {
    final sentence = _sentences.settled();
    _deliver(sentence);
    if (_gate.taken(sentence)) _setHearing(false);
  }

  void _deliver(String? sentence) {
    if (sentence == null) return;
    _trace('sentence', {
      'text': sentence,
      'other': _alternates.skip(1).toList(),
      'command': '${severalCommands(sentence) ?? parseVoiceCommand(sentence)}',
    });
    _backoff.reset();
    _onSentence?.call(sentence, alternates: _alternates);
  }

  void _error(SpeechRecognitionError e) {
    _trace('mic error', {'error': e.errorMsg, 'permanent': e.permanent});
    // Nobody talking is no failure: go on after a second, not at once.
    final quiet = e.errorMsg == 'error_no_match' || e.errorMsg == 'error_speech_timeout';
    if (quiet) {
      if (_turn.quiet()) _backoff.reset(); // it listened: the next failure is a first one again
      _choice.quiet();
      _worked();
      _scheduleRestart(ListenBackoff.afterQuiet);
      return;
    }
    if (e.errorMsg == 'error_client' || e.errorMsg == 'error_busy') {
      final pause = _turn.refused();
      if (!_turn.failing) return _scheduleRestart(pause);
    }
    _turn.answered();
    _failed(e.errorMsg);
  }

  void _failed([String error = 'error_unknown']) {
    if (!_active) return;
    if (_choice.failed(error) == ListenReaction.giveUp) {
      _active = false;
      _setHearing(false);
      _beep.close();
      _headset.release();
      _onFailure?.call();
      return;
    }
    _health.failed(error);
    _tell();
    // Never gives up in a dead spot: pause (1 s up to 10 s) and try again.
    _scheduleRestart(_backoff.failed()); // 1 s, 2 s, 5 s, then 10 s
  }

  void _scheduleRestart(Duration after) {
    if (!_active) return;
    _restart?.cancel();
    _restart = Timer(after, _listen);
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
    _watch?.cancel();
    _settle?.cancel();
    _setHearing(false);
    await _beep.close();
    try {
      await _stt.cancel();
    } catch (_) {} // closing down: nothing left to do
    await _headset.release();
  }
}
