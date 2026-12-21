import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'limit_groups.dart';
import 'own_limit.dart';

const _countsKey = 'limit_counts';

/// How often each value was picked, kept on the device. The order of the
/// values is frozen when a drive starts ([beginDrive]) and stays until the next
/// drive, so no button jumps away under the finger. Counting goes on at once.
class LimitRanking {
  final Map<int, int> _counts = {};
  List<int>? _frozen;
  Future<void>? _loading;

  /// Loads the counts once; later calls return the same future.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final raw = (await SharedPreferences.getInstance()).getStringList(_countsKey) ?? const [];
    for (final e in raw) {
      final parts = e.split(':');
      final sign = int.tryParse(parts.first), n = parts.length == 2 ? int.tryParse(parts[1]) : null;
      if (sign == null || n == null || !allLimitValues.contains(sign)) continue;
      _counts[sign] = (_counts[sign] ?? 0) + n;
    }
  }

  /// Freezes the order for the drive that starts now.
  Future<void> beginDrive() async {
    await load();
    _frozen = _sorted();
  }

  /// The values to show, most picked first; ascending without counts, the
  /// lifting sign last among equals.
  List<int> get order => _frozen ?? _sorted();

  int countOf(int sign) => _counts[sign] ?? 0;

  /// A pick of [sign]. Counted at once, saved in the background.
  void count(int sign) {
    if (!allLimitValues.contains(sign)) return;
    _counts[sign] = countOf(sign) + 1;
    unawaited(_save());
  }

  List<int> _sorted() {
    final values = allLimitValues.toList();
    // The lifting sign (0) is sorted by its place at the end, not by its value.
    int rank(int v) => v == liftSign ? 1000 : v;
    values.sort((a, b) {
      final byCount = countOf(b).compareTo(countOf(a));
      return byCount != 0 ? byCount : rank(a).compareTo(rank(b));
    });
    return values;
  }

  Future<void> _save() async {
    await load();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_countsKey, [for (final e in _counts.entries) '${e.key}:${e.value}']);
  }
}
