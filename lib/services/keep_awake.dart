import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while navigating.
class KeepAwake {
  Future<void> set(bool on) async {
    try {
      await (on ? WakelockPlus.enable() : WakelockPlus.disable());
    } catch (_) {
      // The screen may simply turn off on devices without this feature.
    }
  }
}
