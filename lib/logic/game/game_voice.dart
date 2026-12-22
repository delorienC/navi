import 'package:latlong2/latlong.dart';

import '../../texts_game.dart';
import '../../texts_length.dart';
import '../../texts_mic.dart';
import '../drive_actions.dart';
import '../voice_command.dart';
import 'road_sign.dart';
import 'sign_kind.dart';

/// What the voice commands do in the game mode: signs, corrections and the
/// points for limits, town and roadworks. Confirmations are short and stay
/// silent while Navi says something else, so no warning is cut off.
class GameVoice {
  final DriveActions _actions;
  final void Function(String text) _say;
  final void Function(String text) _show;
  final bool Function() _busy;

  final DateTime Function() _now;

  /// Signs may be moved back this long after they were set, like a limit.
  static const movable = Duration(minutes: 2);

  /// Told the sign just saved, for the picture that flies to the list.
  final void Function(SignKind sign) _saved;

  /// Told when signs lie behind the car after "minus ... Meter".
  void Function(List<RoadSign> signs, int meters)? onPlaced;

  GameVoice(this._actions, this._say, this._show, this._busy, this._now, this._saved);

  Future<void> setOn(bool on) async {
    await _actions.game.setOn(on);
    _show(on ? GameTexts.onBanner : GameTexts.offBanner);
  }

  void _tell(String text, {String? banner}) {
    if (!_busy()) _say(text);
    _show(banner ?? text);
  }

  /// Signs at the car, or [meters] before the place where the driver began to
  /// speak ([spokenAt]); [length] is how far the last one named holds. Returns
  /// how to give it a length later. Nothing happens while the game is off.
  Future<bool Function(int length)?> report(ReportSigns command,
      {int? meters, DateTime? spokenAt, int? length}) async {
    final game = _actions.game;
    await game.load();
    if (!game.on) return null;
    // Without "minus", too, the sign is where the driver began to speak.
    final here = _actions.here(meters ?? (spokenAt == null ? null : 0), spokenAt: spokenAt);
    if (here == null) {
      _tell(GameTexts.noPosition);
      return null;
    }
    final added = await game.add(command.kinds, here.at, here.bearing);
    final kind = command.kinds.last;
    RoadSign? lengthen(int m) => game.lengthen(kind, here.at, here.bearing, m);
    bool later(int m) {
      if (lengthen(m) == null) return false;
      _tell(LengthTexts.said(kind.said, m), banner: LengthTexts.banner(kind.label, m));
      return true;
    }

    if (added.fresh.isEmpty) {
      _actions.nothingToMove();
      final before = length == null ? null : lengthen(length);
      if (before == null) {
        _tell(GameTexts.already);
      } else {
        _actions.remember(() async => game.unlengthen(before), moveBack: (_) => false);
        _tell(LengthTexts.said(kind.said, length!), banner: LengthTexts.banner(kind.label, length));
      }
      return later;
    }
    if (length != null) lengthen(length);
    final fresh = [...added.fresh];
    final names = [for (final s in fresh) s.kind.label];
    final said = [for (final s in fresh) s.kind.said];
    final set = _now();
    final spot = _actions.here(0, spokenAt: spokenAt)?.at ?? here.at;
    _actions.remember(() async => game.takeBack(fresh),
        moveBack: (m) => _now().difference(set) <= movable && _move(fresh, spot, m));
    final what = names.join(', ');
    _saved(fresh.first.kind);
    if (meters != null) onPlaced?.call(fresh, meters);
    if (meters != null) {
      _tell(GameTexts.moved(said, meters),
          banner: MicTexts.heardBack(length == null ? what : '$what, ${LengthTexts.shown(length)}', meters));
    } else if (length != null) {
      _tell(LengthTexts.said(said.join(' und '), length), banner: LengthTexts.banner(what, length));
    } else {
      _tell(GameTexts.saved(said), banner: GameTexts.understood(what));
    }
    return later;
  }

  /// "minus 20 Meter" after the signs: counted from [spot], where the driver
  /// said them. Said again, the last number holds.
  bool _move(List<RoadSign> signs, LatLng spot, int meters) {
    final to = _actions.placeBefore(spot, meters);
    if (to == null) return false;
    final bearing = _actions.bearingAt(to);
    final moved = <String>[];
    for (var i = 0; i < signs.length; i++) {
      _actions.game.move(signs[i], to, bearing);
      signs[i] = signs[i].movedTo(to, bearing);
      moved.add(signs[i].kind.said);
    }
    final shown = [for (final s in signs) s.kind.label].join(', ');
    _tell(GameTexts.moved(moved, meters), banner: MicTexts.heardBack(shown, meters));
    onPlaced?.call(signs, meters);
    return true;
  }

  /// More than the most metres "minus" takes; silent while the game is off.
  Future<void> tooFar({required bool alone}) async {
    await _actions.game.load();
    if (!_actions.game.on || (alone && !_actions.movesSigns)) return;
    _tell(GameTexts.tooFarSpoken, banner: GameTexts.tooFarBanner);
  }

  Future<void> remove(RemoveSign command) async {
    final game = _actions.game;
    await game.load();
    if (!game.on) return;
    final here = _actions.here(null);
    if (here == null) return _tell(GameTexts.noPosition);
    final sign = await game.delete(command.matches, here.at, here.bearing) ??
        (command.otherwise.isEmpty ? null : await game.delete(command.otherwise, here.at, here.bearing));
    if (sign == null) {
      return _tell(GameTexts.nothingFound, banner: GameTexts.nothingToRemove(command.kind.label));
    }
    _actions.remember(() async => game.restore(sign), moveBack: (_) => false);
    if (sign.kind == SignKind.trafficLight || (sign.kind.bare && sign.kind != SignKind.digitalSign)) {
      final name = sign.kind == SignKind.trafficLight ? sign.kind.said : sign.kind.label;
      return _tell(GameTexts.lightRemovedSpoken, banner: GameTexts.lightRemoved(name));
    }
    _tell(GameTexts.removed(sign.kind.said), banner: GameTexts.understood(GameTexts.removed(sign.kind.label)));
  }

  /// A correction made by the input that began at [before] inputs ("Baustelle
  /// weg"): one point in the game mode, taken back with "zurück".
  Future<void> correction(int before) async {
    final game = _actions.game;
    await game.load();
    if (!game.on) return;
    game.correct();
    _actions.alsoUndo(before, game.uncorrect);
  }

  /// Runs [input] and gives a point for it under [key] in the game mode. The
  /// point goes with "zurück", if the input can be taken back.
  Future<void> score(String key, void Function() input, {int? meters, DateTime? spokenAt}) async {
    final here = _actions.here(meters, spokenAt: spokenAt);
    final before = _actions.inputs;
    input();
    final game = _actions.game;
    if (here == null) return;
    await game.load();
    if (!game.on) return;
    final entry = await game.count(key, here.at, here.bearing);
    if (entry != null) _actions.alsoUndo(before, () => game.uncount(entry));
  }
}
