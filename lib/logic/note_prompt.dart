import 'dart:async';

import 'drive_notes.dart';

/// Keeps the list for after the drive until it may be shown: at once if the
/// car stands, else when it has stood still. Nothing is shown while driving.
/// The list is only in memory; a new drive or [holdFor] without standing still
/// throws it away.
class NotePrompt {
  /// Slower than this counts as standing.
  static const standKmh = 5.0;

  final DateTime Function() _now;
  final void Function() _onChange;
  final Duration standFor;
  final Duration holdFor;

  List<DriveNote>? _held;
  DateTime? _heldAt;
  bool _waitForStand = false;
  DateTime? _standSince;
  Timer? _timer;

  NotePrompt(
    this._now,
    this._onChange, {
    this.standFor = const Duration(seconds: 5),
    this.holdFor = const Duration(minutes: 10),
  });

  /// The drive ended at [kmh]. An empty list is dropped: nothing is shown.
  void hold(List<DriveNote> notes, {required double kmh}) {
    discard();
    if (notes.isEmpty) return;
    _held = List.of(notes);
    _heldAt = _now();
    _waitForStand = kmh > standKmh;
    if (_waitForStand) _watchStand();
    _onChange();
  }

  /// Every speed measured, also after the drive ended.
  void onSpeed(double kmh) {
    if (kmh >= standKmh) {
      _standSince = null;
      _timer?.cancel();
      return;
    }
    if (_standSince == null) {
      _standSince = _now();
      if (_held != null) _watchStand();
    }
  }

  /// A timer for the case that no further fix arrives while standing.
  void _watchStand() {
    _timer?.cancel();
    final since = _standSince;
    if (since == null) return;
    final left = standFor - _now().difference(since);
    _timer = Timer(left.isNegative ? Duration.zero : left + const Duration(milliseconds: 20), _onChange);
  }

  /// True if the list may be shown now.
  bool get ready {
    final held = _held;
    if (held == null) return false;
    if (_now().difference(_heldAt!) > holdFor) {
      discard();
      return false;
    }
    if (!_waitForStand) return true;
    final since = _standSince;
    return since != null && _now().difference(since) >= standFor;
  }

  /// Hands the list over, once; null if there is none to show yet.
  List<DriveNote>? take() {
    if (!ready) return null;
    final notes = _held;
    discard();
    return notes;
  }

  void discard() {
    _held = null;
    _heldAt = null;
    _waitForStand = false;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => discard();
}
