import 'package:flutter/foundation.dart';

import '../services/own_trail.dart';
import '../services/signs_backup.dart';
import '../services/storage_service.dart';
import '../services/town_gate.dart';
import 'camera_watch.dart';
import 'navi_controller.dart';
import 'road_reports.dart';
import 'speed_watch.dart';
import 'game/sign_game.dart';

/// How forgetting went: all gone, nothing touched, or some gone and only in the backup.
enum ResetEnd { done, untouched, onlySaved }

/// Forgets the limits, signs, town borders and roadworks the driver and the camera have
/// marked, and brings them back. Favourites, routes, maps and points stay.
class SignsReset {
  final NaviController _c;
  final SignsBackup _backup;
  SignsReset(this._c, {SignsBackup? backup}) : _backup = backup ?? SignsBackup();

  /// Only while the car stands and no drive is on: what holds now would be lost.
  bool get allowed => !_c.navigating && !_c.free.active && _c.speed < CameraWatch.moving;

  /// Tells when [allowed] may have changed.
  Listenable get changes => _c;

  /// When the backup was made, null if there is none.
  Future<DateTime?> savedAt() async {
    try {
      return (await _backup.read())?.at;
    } catch (_) {
      return null;
    }
  }

  /// Saves everything first. If that fails nothing is forgotten.
  Future<ResetEnd> reset() async {
    if (!allowed) return ResetEnd.untouched;
    final SignsSaved now;
    try {
      now = await _now();
      if (!now.isEmpty) await _backup.add(now);
    } catch (_) {
      return ResetEnd.untouched;
    }
    try {
      await _c.limits.changeMarks((_) => (limit: const [], length: const [], trails: const [], gates: const []));
      await _c.reports.forgetWorks();
      await _c.game.forgetAll();
      if (!(await _now()).isEmpty) throw const FormatException();
      await _c.tripInputs.forgetAll();
      return ResetEnd.done;
    } catch (_) {
      try {
        await _merge(now); // as it was
        return ResetEnd.untouched;
      } catch (_) {
        return ResetEnd.onlySaved;
      }
    }
  }

  /// Adds the backup to what is marked by now. False if that failed; then it stays.
  Future<bool> bringBack() async {
    if (!allowed) return false;
    try {
      final saved = await _backup.read();
      if (saved == null) return false;
      await _merge(saved);
      await _backup.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<SignsSaved> _now() async {
    late SavedMarks marks;
    await _c.limits.changeMarks((now) => marks = now);
    return SignsSaved(
      at: DateTime.now(),
      limit: marks.limit,
      length: marks.length,
      trails: marks.trails,
      gates: marks.gates,
      works: await _c.reports.savedWorks(),
      signs: await _c.game.savedSigns(),
    );
  }

  /// Throws unless all of it is on the phone afterwards.
  Future<void> _merge(SignsSaved old) async {
    await _c.limits.changeMarks((now) {
      final trails = now.trails.map(OwnTrail.decode).nonNulls.toList();
      final gates = now.gates.map(TownGate.decode).nonNulls.toList();
      // From the newest back: of two for the same place the newer one counts.
      final oldTrails = <String>[], oldGates = <String>[];
      for (final raw in old.trails.reversed) {
        final t = OwnTrail.decode(raw);
        if (now.trails.contains(raw) || t != null && trails.any((x) => sameStretch(x, t))) continue;
        oldTrails.insert(0, raw);
        if (t != null) trails.add(t);
      }
      for (final raw in old.gates.reversed) {
        final g = TownGate.decode(raw);
        if (now.gates.contains(raw) || g != null && gates.any(g.sameAs)) continue;
        oldGates.insert(0, raw);
        if (g != null) gates.add(g);
      }

      return (
        limit: now.limit.isEmpty ? old.limit : now.limit,
        length: now.limit.isEmpty ? old.length : now.length,
        trails: _last([...oldTrails, ...now.trails], StorageService.maxOwnTrails),
        gates: _last([...oldGates, ...now.gates], StorageService.maxTownGates),
      );
    });
    await _c.reports.bringBack(old.works);
    await _c.game.bringBack(old.signs);
    final now = await _now(), works = _c.reports.all.where((r) => !r.blocks);
    if (now.signs.length != _c.game.signs.length || now.works.length != works.length) throw const FormatException();
  }

  static List<String> _last(List<String> all, int most) => all.length > most ? all.sublist(all.length - most) : all;
}
