import '../texts_timed.dart';

/// The hours in which an own limit holds, e.g. 6 to 22 or, over midnight,
/// 22 to 6. Minutes since midnight; the end is not part of the window.
class TimeWindow {
  final int from;
  final int to;

  const TimeWindow(this.from, this.to);

  static const dayMinutes = 1440;

  /// A window needs two different times within one day.
  static bool valid(int from, int to) =>
      from >= 0 && from < dayMinutes && to >= 0 && to < dayMinutes && from != to;

  bool get overMidnight => from > to;

  /// True if [t] lies inside the window.
  bool contains(DateTime t) {
    final m = t.hour * 60 + t.minute;
    return overMidnight ? (m >= from || m < to) : (m >= from && m < to);
  }


  /// The next time of day the state changes, from [t] on.
  int nextSwitch(DateTime t) => contains(t) ? to : from;

  /// "6–22", "6:30–22"; the short form for the sign.
  String get label => '${_hm(from)}–${_hm(to)}';

  /// The same with "Uhr", for the board on the big sign.
  String get labelUhr => TimedTexts.withUhr(label);

  static String hm(int minutes) => _hm(minutes);

  static String _hm(int m) {
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? '$h' : '$h:${r.toString().padLeft(2, '0')}';
  }

  /// Spoken form of one time: "6" or "6 Uhr 30" without the Uhr of the end.
  static String spoken(int m) {
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? '$h' : TimedTexts.hourAndMinute(h, r);
  }

  List<int> toJson() => [from, to];

  static TimeWindow? fromJson(Object? v) {
    if (v is! List || v.length != 2 || v[0] is! int || v[1] is! int) return null;
    return valid(v[0] as int, v[1] as int) ? TimeWindow(v[0] as int, v[1] as int) : null;
  }

  @override
  bool operator ==(Object other) => other is TimeWindow && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'TimeWindow($label)';
}
