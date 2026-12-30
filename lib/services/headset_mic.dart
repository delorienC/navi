import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lets the speech recogniser hear through a Bluetooth headset if one is connected.
abstract class HeadsetMic {
  /// True while the headset is really the microphone, false for the phone's own.
  ValueListenable<bool> get used;

  /// From now on through the headset, also through one connected later.
  Future<void> use();

  /// Back to the phone; the headset gets its good sound for music again.
  Future<void> release();
}

/// Android only (HeadsetMic.kt); on iOS the recognition takes a headset by itself.
class PlatformHeadsetMic implements HeadsetMic {
  static const _channel = MethodChannel('navi/headset_mic');
  final bool _android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final _used = ValueNotifier(false);

  /// The first Android version that lets an app choose the headset.
  static const _since = 31;

  /// True if this phone can hear through a headset because Navi asks for it.
  static Future<bool> supported() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return (await const MethodChannel('navi/device').invokeMethod<int>('sdk') ?? 0) >= _since;
    } catch (_) {
      return false; // unknown counts as old
    }
  }

  @override
  ValueListenable<bool> get used => _used;

  @override
  Future<void> use() async {
    if (!_android) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'used') _used.value = call.arguments == true;
    });
    await _call('use');
  }

  @override
  Future<void> release() async {
    if (_android) await _call('release');
  }

  Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {} // without the channel the phone's own microphone hears
  }
}
