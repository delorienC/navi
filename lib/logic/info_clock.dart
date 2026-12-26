import 'dart:async';

import 'package:flutter/foundation.dart';

/// Hints that only inform (where the route comes from, how good the map is)
/// are shown for a while and then go; warnings are none of these. One such
/// hint is shown once per drive (Susi, wish of Dimitrios).
class InfoClock extends ChangeNotifier {
  static const shown = Duration(seconds: 8);

  /// So long a hint stays away, even if its reason came anew.
  static const rest = Duration(minutes: 5);

  final DateTime Function() _now;
  InfoClock([this._now = DateTime.now]);

  final _running = <String, Timer>{};
  final _done = <String, DateTime>{};
  final _ended = <String>{}; // the reason went away since it was shown

  /// Whether hint [kind] is to be shown while its reason [holds]. [again]: once
  /// more in the same drive if the reason went and came back after [rest].
  bool wants(String kind, {required bool holds, bool again = false}) {
    if (!holds) {
      _ended.add(kind);
      return false;
    }
    final done = _done[kind];
    if (done == null) return true;
    if (!again || !_ended.contains(kind) || _now().difference(done) < rest) return false;
    _done.remove(kind);
    return true;
  }

  /// Hint [kind] is on the screen now; from here its time runs.
  void seen(String kind) {
    _ended.remove(kind);
    if (_running.containsKey(kind) || _done.containsKey(kind)) return;
    _running[kind] = Timer(shown, () {
      _running.remove(kind);
      _done[kind] = _now();
      notifyListeners();
    });
  }

  /// A new drive: everything may be said once again.
  void reset() {
    for (final t in _running.values) {
      t.cancel();
    }
    _running.clear();
    _done.clear();
    _ended.clear();
  }

  @override
  void dispose() {
    reset();
    super.dispose();
  }
}
