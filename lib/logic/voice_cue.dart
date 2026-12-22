/// What a voice command was about, for the picture that flies across the map.
enum CueKind { limit, liftLimit, town, townEnd, roadworks, roadworksEnd, closure, jam }

/// One understood voice command. [id] counts up, so the same command twice in
/// a row still counts as two cues.
class VoiceCue {
  final int id;
  final CueKind kind;

  /// The limit of "Tempolimit 50" or "Baustelle 70", else null.
  final int? kmh;

  const VoiceCue(this.id, this.kind, [this.kmh]);

  @override
  String toString() => 'VoiceCue($id, $kind, $kmh)';
}
