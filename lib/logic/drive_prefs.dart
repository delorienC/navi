import '../services/storage_service.dart';
import 'voice_level.dart';
import '../services/voice_service.dart';

/// What the driver switches while driving: the voice and the head-up view.
class DrivePrefs {
  final StorageService _storage;
  final VoiceService _voice;
  final void Function() _onChange;

  VoiceLevel voiceLevel = VoiceLevel.on;
  bool headUp = false;
  bool headUpHintSeen = false;

  DrivePrefs(this._storage, this._voice, this._onChange);

  /// Reads the saved choices; [stillWanted] says whether the screen is still there.
  Future<void> load(bool Function() stillWanted) async {
    final voice = await _storage.voiceLevel();
    final hintSeen = await _storage.headUpHintSeen();
    if (!stillWanted()) return;
    voiceLevel = voice;
    headUpHintSeen = hintSeen;
    _voice.level = voice;
  }

  /// Says a warning (at "on" and "only warnings").
  void warn(String text) => _voice.warn(text);

  /// The next sound level: on, warnings only, off, on.
  VoiceLevel toggleVoice() {
    voiceLevel = voiceLevel.next;
    _voice.level = voiceLevel;
    if (!voiceLevel.saysAll) _voice.stop();
    _storage.setVoiceLevel(voiceLevel);
    _onChange();
    return voiceLevel;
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
