import '../services/battery_service.dart';

/// What the phone shows during a drive.
enum UseView { map, headUp, hidden }

/// What runs while the battery is measured; each combination is counted on its own.
typedef UseState = ({UseView view, bool mic, bool camera});

/// Time without a cable and what the battery lost in it.
class UsePart {
  final double seconds;

  /// Percent of the full battery.
  final double percent;
  const UsePart(this.seconds, this.percent);

  static const none = UsePart(0, 0);

  /// Below this the numbers say nothing.
  static const enough = Duration(minutes: 5);

  UsePart operator +(UsePart o) => UsePart(seconds + o.seconds, percent + o.percent);

  /// Percent of the battery per hour; null while too little was measured.
  double? get perHour => seconds < enough.inSeconds ? null : (percent < 0 ? 0 : percent) / seconds * 3600;
}

/// What the battery of the whole phone lost during one drive.
class DriveUse {
  final DateTime start;
  final Map<UseState, UsePart> parts;

  /// Time on a cable: not measured.
  double pluggedSeconds;

  BatteryReading? _last;
  DateTime? _lastAt;

  /// The full battery in microampere hours, estimated at the first reading.
  double? _full;

  /// No phone has less: such a counter tells something else and is not used.
  static const _smallest = 500000;

  DriveUse(this.start, {Map<UseState, UsePart>? parts, this.pluggedSeconds = 0}) : parts = parts ?? {};

  UsePart get total => parts.values.fold(UsePart.none, (a, b) => a + b);

  /// Time measured and time on a cable together.
  double get wholeSeconds => total.seconds + pluggedSeconds;

  /// A new reading; [state] held since the one before.
  void add(BatteryReading r, DateTime at, UseState state) {
    final last = _last, lastAt = _lastAt;
    _last = r;
    _lastAt = at;
    final charge = r.chargeUah;
    if (charge != null && r.percent > 0) {
      final full = charge * 100 / r.percent;
      if (full >= _smallest) _full ??= full;
    }
    if (last == null || lastAt == null) return;
    final seconds = at.difference(lastAt).inMilliseconds / 1000;
    if (seconds <= 0) return; // the clock was set back
    if (last.plugged || r.plugged) {
      pluggedSeconds += seconds;
      return;
    }
    parts[state] = (parts[state] ?? UsePart.none) + UsePart(seconds, _lost(last, r));
  }

  double _lost(BatteryReading a, BatteryReading b) {
    final full = _full, before = a.chargeUah, after = b.chargeUah;
    if (full == null || before == null || after == null) return (a.percent - b.percent).toDouble();
    return (before - after) * 100 / full;
  }

  Map<String, Object?> toJson() => {
    'start': start.toIso8601String(),
    'plugged': pluggedSeconds,
    'parts': [
      for (final MapEntry(key: k, value: v) in parts.entries)
        {'view': k.view.name, 'mic': k.mic, 'camera': k.camera, 's': v.seconds, 'p': v.percent},
    ],
  };

  static DriveUse fromJson(Map<String, dynamic> j) => DriveUse(
    DateTime.parse(j['start'] as String),
    pluggedSeconds: (j['plugged'] as num).toDouble(),
    parts: {
      for (final p in (j['parts'] as List).cast<Map<String, dynamic>>())
        (view: UseView.values.byName(p['view'] as String), mic: p['mic'] as bool, camera: p['camera'] == true): UsePart(
          (p['s'] as num).toDouble(),
          (p['p'] as num).toDouble(),
        ),
    },
  );
}

/// The parts of all [drives] whose state fits, together.
UsePart useWhere(Iterable<DriveUse> drives, bool Function(UseState) fits) => [
  for (final d in drives)
    for (final MapEntry(key: k, value: v) in d.parts.entries)
      if (fits(k)) v,
].fold(UsePart.none, (a, b) => a + b);
