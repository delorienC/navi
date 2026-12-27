import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while navigating.
class KeepAwake {
  /// Whether something keeps the screen on already.
  Future<bool> get held async {
    try {
      return await WakelockPlus.enabled;
    } catch (_) {
      // unknown counts as not held
      return false;
    }
  }

  Future<void> set(bool on) async {
    try {
      await (on ? WakelockPlus.enable() : WakelockPlus.disable());
    } catch (_) {
      // The screen may simply turn off on devices without this feature.
    }
  }
}
