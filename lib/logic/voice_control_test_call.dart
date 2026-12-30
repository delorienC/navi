part of 'voice_control.dart';

/// The answer to the test announcement.
extension VoiceControlTestCall on VoiceControl {
  void _answerTest({required bool clear}) {
    testRun.finish(positive: clear);
    final text = clear ? TestCallTexts.positive : TestCallTexts.negative;
    _say(text);
    if (clear) {
      _show(text);
    } else {
      _problem = text; // the red pill stays until tapped
      _changed();
    }
    if (_testTurnedOn) {
      _testTurnedOn = false;
      unawaited(disable(announce: false));
    }
  }

  /// The button: Navi waits for "Testansage". A switched-off microphone is
  /// switched on for it and off again after.
  Future<void> startTestCall() async {
    if (testRun.waiting) return;
    _testTurnedOn = false;
    if (!_on) {
      if (await enable(announce: false) != MicResult.on) return;
      _testTurnedOn = true;
    }
    testRun.begin(() => _answerTest(clear: false));
  }
}
