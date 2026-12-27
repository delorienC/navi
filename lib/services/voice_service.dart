import 'package:flutter_tts/flutter_tts.dart';

import '../logic/voice_level.dart';

/// Sprachausgabe der Fahranweisungen auf Deutsch.
class VoiceService {
  final FlutterTts _tts = FlutterTts();
  /// What may be said: [say] needs [VoiceLevel.on], [warn] also works at warnings only.
  VoiceLevel level = VoiceLevel.on;
  /// Told every text that is really spoken (the microphone must not hear it).
  void Function(String text)? onSpoken;
  bool _ready = false;
  bool _speaking = false;
  DateTime? _since;
  Duration _longest = _cap;

  /// Nobody waits longer for the end of a text, should the phone not tell it.
  static const _cap = Duration(seconds: 20);

  /// The longest time [text] can take.
  static Duration longest(String text) {
    final t = const Duration(milliseconds: 2500) + const Duration(milliseconds: 110) * text.length;
    return t < _cap ? t : _cap;
  }

  /// True while a text is being spoken.
  bool get speaking =>
      _speaking && _since != null && DateTime.now().difference(_since!) < _longest;

  Future<void> init() async {
    if (_ready) return;
    try {
      await _tts.setLanguage('de-DE');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(false);
      // iOS: Ansagen auch bei Stummschalter, andere Audioquellen leiser stellen.
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.duckOthers,
        IosTextToSpeechAudioCategoryOptions.interruptSpokenAudioAndMixWithOthers,
      ]);
      _tts.setStartHandler(_started);
      _tts.setCompletionHandler(() => _speaking = false);
      _tts.setCancelHandler(_cancelled);
      _tts.setErrorHandler((_) => _speaking = false);
      _ready = true;
    } catch (_) { // no speech output: Navi drives on silently
      _ready = false;
    }
  }

  void _started() {
    _speaking = true;
    _since = DateTime.now();
  }

  /// The cancel of the text that the new one replaced must not end the new one.
  void _cancelled() {
    final since = _since;
    if (since != null && DateTime.now().difference(since) < const Duration(milliseconds: 500)) return;
    _speaking = false;
  }

  /// Turn instructions and other talk: only at "on".
  Future<void> say(String text) async {
    if (!level.saysAll) return;
    await _speak(text);
  }

  /// A warning: at "on" and "warnings only".
  Future<void> warn(String text) async {
    if (!level.saysWarnings) return;
    await _speak(text);
  }

  Future<void> _speak(String text) async {
    onSpoken?.call(text);
    await init();
    try {
      await _tts.stop();
      _longest = longest(text);
      _started();
      await _tts.speak(text);
    } catch (_) {} // a sentence not spoken must not stop the drive
  }

  Future<void> stop() async {
    _speaking = false;
    try {
      await _tts.stop();
    } catch (_) {} // nothing to stop then
  }
}
