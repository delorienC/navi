import 'package:flutter/services.dart';

/// The battery of the phone at one moment. What a phone does not tell is null.
class BatteryReading {
  final int percent;

  /// The charge left in microampere hours: finer than whole percent.
  final int? chargeUah;

  /// The current in microamperes; the sign differs from phone to phone.
  final int? currentUa;
  final int? milliVolt;
  final double? celsius;

  /// On a cable or charging pad: nothing can be said about the use.
  final bool plugged;

  const BatteryReading({
    required this.percent,
    this.chargeUah,
    this.currentUa,
    this.milliVolt,
    this.celsius,
    this.plugged = false,
  });

  /// Null for an answer that makes no sense. Android answers 0 or the smallest
  /// number for what the phone does not measure.
  static BatteryReading? parse(Map<Object?, Object?>? m) {
    final percent = m?['percent'];
    if (m == null || percent is! int || percent < 0 || percent > 100) return null;
    int? number(String key) {
      final v = m[key];
      return v is int && v != 0 && v.abs() < 0x7fffffff ? v : null;
    }

    final charge = number('chargeUah'), tenths = number('tenthsCelsius');
    return BatteryReading(
      percent: percent,
      chargeUah: charge != null && charge > 0 ? charge : null,
      currentUa: number('currentUa'),
      milliVolt: number('milliVolt'),
      celsius: tenths == null ? null : tenths / 10,
      plugged: m['plugged'] == true,
    );
  }
}

/// Asks the phone for its battery. Only Android answers so far.
class BatteryService {
  static const _channel = MethodChannel('navi/battery');

  Future<BatteryReading?> read() async {
    try {
      return BatteryReading.parse(await _channel.invokeMethod<Map<Object?, Object?>>('read'));
    } on PlatformException catch (_) {
      return null; // unknown: nothing is measured
    } on MissingPluginException catch (_) {
      return null; // not Android
    }
  }
}
