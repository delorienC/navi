import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

/// Where errors that the app gets over are noted, so that a test drive can be
/// read again. Only the place in the code and the type of the error: the text
/// of an error can hold positions.
class ErrorTrace {
  /// Writes one note; false while nothing is written. Set in the app's isolate.
  static bool Function(String where, String kind)? sink;

  static final _written = <(String, String)>{};

  /// In another isolate, which has no log: the notes to take back.
  static List<(String, String)>? _carried;

  static void note(String where, Object error) => _put((where, '${error.runtimeType}'));

  /// Each pair of place and type is written once per start of the app.
  static void _put((String, String) note) {
    final carried = _carried;
    if (carried != null) return carried.add(note);
    if (_written.contains(note)) return;
    if (sink?.call(note.$1, note.$2) ?? false) _written.add(note);
  }

  /// What [work] noted comes with its result (for code in another isolate).
  static Future<(T, List<(String, String)>)> carry<T>(FutureOr<T> Function() work) async {
    final before = _carried, notes = _carried = <(String, String)>[];
    try {
      return (await work(), notes);
    } finally {
      _carried = before;
    }
  }

  /// Takes over what was noted in another isolate.
  static void takeIn(List<(String, String)> notes) => notes.forEach(_put);

  /// [Isolate.run] that brings the notes of [work] back.
  static Future<T> isolate<T>(FutureOr<T> Function() work) async {
    final (result, notes) = await Isolate.run(() => carry(work));
    takeIn(notes);
    return result;
  }

  @visibleForTesting
  static void reset() {
    sink = null;
    _written.clear();
  }
}
