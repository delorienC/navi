import 'game/sign_kind.dart';

/// What a voice command was about, for the picture that flies across the map.
enum CueKind { limit, liftLimit, town, townEnd, roadworks, roadworksEnd, closure, jam, sign }

/// One understood voice command. [id] counts up, so the same command twice in
/// a row still counts as two cues.
class VoiceCue {
  final int id;
  final CueKind kind;

  /// The limit of "Tempolimit 50" or "Baustelle 70", else null.
  final int? kmh;

  /// The saved sign of the game, for [CueKind.sign].
  final SignKind? sign;

  /// The camera saw it.
  final bool seen;

  const VoiceCue(this.id, this.kind, [this.kmh, this.sign, this.seen = false]);

  @override
  String toString() => 'VoiceCue($id, $kind, $kmh)';
}
