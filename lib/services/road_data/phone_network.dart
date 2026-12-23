import 'package:flutter/services.dart';

/// Two things only the phone's own system knows.
class PhoneNetwork {
  static const _channel = MethodChannel('navi/road_data');

  /// True only if the phone says the connection costs nothing (usually Wi-Fi).
  /// When in doubt: false, so Navi only suggests.
  Future<bool> unmetered() async {
    try {
      return await _channel.invokeMethod<bool>('unmetered') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Loaded data need not fill the iCloud backup (iPhone; Android has no backup).
  Future<void> noBackup(String path) async {
    try {
      await _channel.invokeMethod<void>('noBackup', path);
    } catch (_) {}
  }
}
