import 'package:latlong2/latlong.dart';

import '../../texts_game.dart';
import '../../texts_length.dart';
import '../../texts_mic.dart';
import '../../services/geo_math.dart';
import '../drive_actions.dart';
import '../junctions_ahead.dart';
import '../voice_command.dart';
import 'road_sign.dart';
import 'sign_game.dart';
import 'sign_kind.dart';

typedef Spot = ({LatLng at, double? bearing});

/// What the voice commands do in the game mode: signs, corrections and the
/// points for limits, town and roadworks. Confirmed with a banner, never spoken.
class GameVoice {
  final DriveActions _actions;
  final void Function(String text) _show;
  final DateTime Function() _now;

  /// Signs may be moved back this long after they were set, like a limit.
  static const movable = Duration(minutes: 2);

  /// Signs this near (m) stand at the same junction.
  static const oneJunction = 20.0;

  /// Told the sign just saved, for the picture that flies to the list.
  final void Function(SignKind sign) _saved;

  /// Told when signs lie behind the car after "minus ... Meter".
  void Function(List<RoadSign> signs, int meters)? onPlaced;

  GameVoice(this._actions, this._show, this._now, this._saved);

  Future<void> setOn(bool on) async {
    await _actions.game.setOn(on);
    _show(on ? GameTexts.onBanner : GameTexts.offBanner);
  }

  /// Signs at the car, or [meters] before the place where the driver began to
  /// speak ([spokenAt]); [length] is how far the last one named holds. Returns
  /// how to give it a length later. Nothing happens while the game is off.
  Future<bool Function(int length)?> report(ReportSigns command, {int? meters, DateTime? spokenAt, int? length}) async {
    final game = _actions.game;
    await game.load();
    if (!game.shows) return null;
    // Without "minus", too, the sign is where the driver began to speak.
    final here = _actions.here(meters ?? (spokenAt == null ? null : 0), spokenAt: spokenAt);
    if (here == null) {
      _show(GameTexts.noPosition);
      return null;
    }
    // "Vorfahrt" belongs to the junction; metres the driver said count exactly.
    final places = {
      if (meters == null)
        for (final k in command.kinds) k: ?_actions.junctionFor(k, here.at),
    };
    final added = await _add(command.kinds, here, places);
    final kind = command.kinds.last, place = places[kind] ?? here;
    RoadSign? lengthen(int m) => game.lengthen(kind, place.at, place.bearing, m);
    bool later(int m) {
      if (lengthen(m) == null) return false;
      _show(LengthTexts.banner(kind.label, m));
      return true;
    }

    if (added.fresh.isEmpty) {
      _actions.nothingToMove();
      final before = length == null ? null : lengthen(length);
      if (before == null) {
        _show(GameTexts.already);
      } else {
        _actions.remember(() async => game.unlengthen(before), moveBack: (_) => false);
        _show(LengthTexts.banner(kind.label, length!));
      }
      return later;
    }
    if (length != null) lengthen(length);
    final fresh = [...added.fresh];
    final names = [for (final s in fresh) s.kind.label];
    final set = _now();
    final spot = _actions.here(0, spokenAt: spokenAt)?.at ?? here.at;
    _actions.remember(
      () async => game.takeBack(fresh),
      moveBack: (m) => _now().difference(set) <= movable && _move(fresh, spot, m),
    );
    final what = names.join(', ');
    _saved(fresh.first.kind);
    if (meters != null) onPlaced?.call(fresh, meters);
    if (meters != null) {
      _show(MicTexts.heardBack(length == null ? what : '$what, ${LengthTexts.shown(length)}', meters));
    } else if (length != null) {
      _show(LengthTexts.banner(what, length));
    } else {
      _show(GameTexts.understood(what));
    }
    return later;
  }

  /// Puts the signs down at the car or at their junction ([places]).
  Future<Added> _add(List<SignKind> kinds, Spot here, Map<SignKind, Spot> places) async {
    final game = _actions.game;
    final there = [
      for (final k in kinds)
        if (!places.containsKey(k)) k,
    ];
    final added = await game.add(there, here.at, here.bearing);
    final fresh = [...added.fresh], known = [...added.known];
    for (final MapEntry(key: kind, value: spot) in places.entries) {
      // Saved earlier where it was said, before the same junction: it moves there.
      for (final s in game.signs) {
        if (s.kind != kind || !RoadSign.sameWay(s.bearing, spot.bearing)) continue;
        final d = distanceMeters(s.at, spot.at);
        if (d <= oneJunction || d > JunctionsAhead.reach[kind]!) continue;
        final its = _actions.junctionFor(kind, s.at);
        if (its != null && distanceMeters(its.at, spot.at) <= oneJunction) game.move(s, spot.at, spot.bearing);
      }
      final more = await game.add([kind], spot.at, spot.bearing, within: oneJunction);
      fresh.addAll(more.fresh);
      known.addAll(more.known);
    }
    fresh.sort((a, b) => kinds.indexOf(a.kind).compareTo(kinds.indexOf(b.kind)));
    return (fresh: fresh, known: known);
  }

  /// "minus 20 Meter" after the signs: counted from [spot], where the driver
  /// said them. Said again, the last number holds.
  bool _move(List<RoadSign> signs, LatLng spot, int meters) {
    final to = _actions.placeBefore(spot, meters);
    if (to == null) return false;
    final bearing = _actions.bearingAt(to);
    for (var i = 0; i < signs.length; i++) {
      _actions.game.move(signs[i], to, bearing);
      signs[i] = signs[i].movedTo(to, bearing);
    }
    final shown = [for (final s in signs) s.kind.label].join(', ');
    _show(MicTexts.heardBack(shown, meters));
    onPlaced?.call(signs, meters);
    return true;
  }

  /// More than the most metres "minus" takes; silent while the game is off.
  Future<void> tooFar({required bool alone}) async {
    await _actions.game.load();
    if (!_actions.game.on || (alone && !_actions.movesSigns)) return;
    _show(GameTexts.tooFarBanner);
  }

  Future<void> remove(RemoveSign command) async {
    final game = _actions.game;
    await game.load();
    final here = _actions.here(null);
    if (here == null) return game.on ? _show(GameTexts.noPosition) : null;
    Future<RoadSign?> delete(Set<SignKind> kinds) => game.delete(kinds, here.at, here.bearing, passed: _actions.passed);
    final sign = !game.on
        ? null
        : await delete(command.matches) ?? (command.otherwise.isEmpty ? null : await delete(command.otherwise));
    // The one of the map goes too, or alone; it shows with the game off as well.
    final show = sign == null || command.absent ? await _actions.hideProvided(command.kind) : null;
    if (sign == null && show == null) {
      if (command.absent) return _show(GameTexts.nothingHere(command.kind.label));
      return game.on
          ? _show(command is RemoveAnySign ? GameTexts.noOldSign : GameTexts.nothingToRemove(command.kind.label))
          : null;
    }
    if (sign == null && game.on) game.correct();
    final counted = sign == null && game.on;
    _actions.remember(() async {
      if (sign != null) game.restore(sign);
      if (counted) game.uncorrect();
      show?.call();
    }, moveBack: (_) => false);
    if (sign == null) return _show(GameTexts.lightRemoved(command.kind.label));
    if (sign.kind == SignKind.trafficLight || (sign.kind.bare && sign.kind != SignKind.digitalSign)) {
      final name = sign.kind == SignKind.trafficLight ? GameTexts.trafficLightSaid : sign.kind.label;
      return _show(GameTexts.lightRemoved(name));
    }
    _show(GameTexts.understood(GameTexts.removed(sign.kind.label)));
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
    if (!game.on || !game.scores) return;
    final entry = await game.count(key, here.at, here.bearing);
    if (entry != null) _actions.alsoUndo(before, () => game.uncount(entry));
  }
}
