import '../services/storage_service.dart';
import '../services/voice_service.dart';

/// What the driver switches while driving: the voice and the head-up view.
class DrivePrefs {
  final StorageService _storage;
  final VoiceService _voice;
  final void Function() _onChange;

  bool voiceOn = true;
  bool headUp = false;
  bool headUpHintSeen = false;

  DrivePrefs(this._storage, this._voice, this._onChange);

  /// Reads the saved choices; [stillWanted] says whether the screen is still there.
  Future<void> load(bool Function() stillWanted) async {
    final voice = await _storage.voiceOn();
    final hintSeen = await _storage.headUpHintSeen();
    if (!stillWanted()) return;
    voiceOn = voice;
    headUpHintSeen = hintSeen;
    _voice.enabled = voice;
  }

  void toggleVoice() {
    voiceOn = !voiceOn;
    _voice.enabled = voiceOn;
    if (!voiceOn) _voice.stop();
    _storage.setVoiceOn(voiceOn);
    _onChange();
  }

  void openHeadUp() {
    headUp = true;
    _onChange();
  }

  void closeHeadUp() {
    headUp = false;
    _onChange();
  }

  void markHeadUpHintSeen() {
    headUpHintSeen = true;
    _storage.setHeadUpHintSeen();
    _onChange();
  }
}
