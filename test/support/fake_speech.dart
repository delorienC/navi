import 'package:navi/services/speech_listener.dart';

/// Replaces the speech recognition: the test calls [say] for a sentence.
class FakeSpeech implements SpeechListener {
  ListenStart result = ListenStart.ok;
  bool permitted = true;
  bool listening = false;
  void Function(String)? _sentence;
  void Function(bool)? _hearing;
  void Function()? _failure;

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<ListenStart> start({
    required void Function(String sentence) onSentence,
    required void Function(bool hearing) onHearing,
    required void Function() onFailure,
  }) async {
    if (result == ListenStart.ok) listening = true;
    _sentence = onSentence;
    _hearing = onHearing;
    _failure = onFailure;
    return result;
  }

  @override
  Future<void> stop() async => listening = false;

  void say(String s) => _sentence?.call(s);
  void hearing(bool h) => _hearing?.call(h);
  void fail() => _failure?.call();
}
