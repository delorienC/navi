import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Reads the phone's barometer while navigating, shows the air pressure and
/// tells when it falls fast (weather, or a steep climb). A phone without a
/// barometer simply shows nothing: [hPa] stays null.
class PressureWatch extends ChangeNotifier {
  final Stream<double> Function() _barometer;
  final Stopwatch _clock;

  /// Called once when the fast fall starts, e.g. for the voice.
  void Function()? onDrop;

  StreamSubscription<double>? _sub;
  double? _smooth;
  bool _dropping = false;
  bool _alert = false;
  Timer? _alertTimer;
  int? _shownHpa;
  final _history = <({Duration at, double hpa})>[];

  PressureWatch({Stream<double> Function()? barometer, Stopwatch? clock})
      : _barometer = barometer ?? _deviceBarometer,
        _clock = clock ?? Stopwatch();

  static Stream<double> _deviceBarometer() =>
      barometerEventStream(samplingPeriod: SensorInterval.normalInterval).map((e) => e.pressure);

  /// A fall of this many hPa within [window] counts as fast (Susi).
  static const dropLimit = 3.0;

  /// The warning ends when the fall is below this.
  static const dropEnd = 1.5;
  static const window = Duration(minutes: 60);

  /// The history needs at least this span before it can warn.
  static const minSpan = Duration(minutes: 5);

  /// The short message stays this long; the arrow stays while [dropping].
  static const alertTime = Duration(seconds: 60);

  /// One history point per this time.
  static const historyStep = Duration(seconds: 30);

  bool get running => _sub != null;

  /// The air pressure in hPa, null while no value came (no barometer).
  double? get hPa => _smooth;

  /// The pressure falls fast (the arrow stays while this is true).
  bool get dropping => _dropping;

  /// The first [alertTime] of a fall: the message replaces the number.
  bool get alert => _alert;

  void start() {
    if (running) return;
    _clock
      ..reset()
      ..start();
    _sub = _barometer().listen(_onReading, onError: (_) => stop(), onDone: stop);
  }

  void _onReading(double value) {
    if (value.isNaN || value <= 0) return;
    final s = _smooth;
    _smooth = s == null ? value : s + (value - s) * 0.15;
    final now = _clock.elapsed;
    if (_history.isEmpty || now - _history.last.at >= historyStep) {
      _history.add((at: now, hpa: _smooth!));
    }
    _history.removeWhere((p) => now - p.at > window);
    _judge(now);
    final shown = _smooth!.round();
    if (shown != _shownHpa) {
      _shownHpa = shown;
      notifyListeners();
    }
  }

  void _judge(Duration now) {
    final oldest = _history.first;
    final drop = now - oldest.at < minSpan ? 0.0 : oldest.hpa - _smooth!;
    final was = _dropping;
    if (!was && drop >= dropLimit) {
      _dropping = true;
      _alert = true;
      _alertTimer?.cancel();
      _alertTimer = Timer(alertTime, () {
        _alert = false;
        notifyListeners();
      });
      onDrop?.call();
      notifyListeners();
    } else if (was && drop < dropEnd) {
      _dropping = false;
      _alert = false;
      _alertTimer?.cancel();
      notifyListeners();
    }
  }

  void stop() {
    final had = _smooth != null;
    _sub?.cancel();
    _sub = null;
    _smooth = null;
    _shownHpa = null;
    _dropping = false;
    _alert = false;
    _alertTimer?.cancel();
    _history.clear();
    _clock.stop();
    if (had) notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
