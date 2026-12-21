import 'package:flutter_tts/flutter_tts.dart';

/// Sprachausgabe der Fahranweisungen auf Deutsch.
class VoiceService {
  final FlutterTts _tts = FlutterTts();
  bool enabled = true;
  bool _ready = false;
  bool _speaking = false;
  DateTime? _since;

  /// True while a text is being spoken.
  bool get speaking =>
      _speaking && _since != null && DateTime.now().difference(_since!) < const Duration(seconds: 20);

  /// Called before every text is spoken (the microphone gives its muted sound
  /// back here, so the voice is never swallowed).
  Future<void> Function()? beforeSpeak;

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
    } catch (_) {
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

  Future<void> say(String text) async {
    if (!enabled) return;
    await init();
    try {
      await beforeSpeak?.call();
      await _tts.stop();
      _started();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    _speaking = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
