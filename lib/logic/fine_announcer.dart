import 'fine_table.dart';

/// Decides when the screen reader says the fine aloud (Diana,
/// specs/diana-strafe.md): only when the step goes up and brings points, at
/// most every 15 seconds, never when going back or staying.
class FineAnnouncer {
  final DateTime Function() _now;
  final Duration gap;
  int? _tier;
  DateTime? _last;

  FineAnnouncer({
    DateTime Function()? now,
    this.gap = const Duration(seconds: 15),
  }) : _now = now ?? DateTime.now;

  /// True if [fine] (null: nothing to pay) is to be announced now.
  bool update(Fine? fine) {
    if (fine == null) {
      _tier = null;
      return false;
    }
    final up = _tier == null || fine.tier > _tier!;
    _tier = fine.tier;
    if (!up || fine.points == 0) return false;
    final last = _last;
    final t = _now();
    if (last != null && t.difference(last) < gap) return false;
    _last = t;
    return true;
  }
}
