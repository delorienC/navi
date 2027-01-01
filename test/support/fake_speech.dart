import 'package:flutter/foundation.dart';
import 'package:navi/logic/listen_health.dart';
import 'package:navi/services/speech_listener.dart';

/// Replaces the speech recognition: the test calls [say] for a sentence.
class FakeSpeech implements SpeechListener {
  ListenStart result = ListenStart.ok;
  bool permitted = true;
  bool listening = false;
  void Function(String, {List<String> alternates})? _sentence;
  void Function(bool)? _hearing;
  void Function()? _failure;
  @override
  void Function(MicTrouble? trouble, String error)? onTrouble;

  @override
  final ValueNotifier<bool> headset = ValueNotifier(false);

  @override
  bool headsetAllowed = false;

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<ListenStart> start({
    required void Function(String sentence, {List<String> alternates}) onSentence,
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

  void say(String s, {List<String> alternates = const []}) => _sentence?.call(s, alternates: alternates);
  void hearing(bool h) => _hearing?.call(h);
  void fail() => _failure?.call();
}
