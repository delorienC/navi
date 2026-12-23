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
}
