import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart';

/// Full screen and full brightness for the head-up view.
class ScreenService {
  Future<void> enterHeadUp() => _ignoreUnsupported(() async {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        await ScreenBrightness.instance.setApplicationScreenBrightness(1);
      });

  Future<void> leaveHeadUp() => _ignoreUnsupported(() async {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        await ScreenBrightness.instance.resetApplicationScreenBrightness();
      });

  /// The view stays usable on devices that do not allow changing the brightness.
  Future<void> _ignoreUnsupported(Future<void> Function() change) async {
    try {
      await change();
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }
}
