/// What is known about the speed limit on a stretch of road.
enum SpeedLimitKind {
  /// A limit in km/h.
  value,

  /// Explicitly no limit (for example "none" or "DE:motorway").
  none,

  /// Missing, unclear or not understood. Nothing may be shown.
  unknown,
}

class SpeedLimit {
  final SpeedLimitKind kind;

  /// Limit in km/h, only set for [SpeedLimitKind.value].
  final int? kmh;

  /// True if a time or weather dependent rule exists (`maxspeed:conditional`).
  /// The value is then only a base value and must not be shown as fixed.
  final bool conditional;

  const SpeedLimit._(this.kind, this.kmh, {this.conditional = false});

  const SpeedLimit.kmh(int value) : this._(SpeedLimitKind.value, value);

  static const none = SpeedLimit._(SpeedLimitKind.none, null);
  static const unknown = SpeedLimit._(SpeedLimitKind.unknown, null);

  /// Same limit, marked as uncertain because of a conditional rule.
  SpeedLimit asConditional() => SpeedLimit._(kind, kmh, conditional: true);

  /// True if the UI may show this as a fixed, trustworthy value.
  bool get showable => !conditional && kind != SpeedLimitKind.unknown;

  @override
  bool operator ==(Object other) =>
      other is SpeedLimit &&
      other.kind == kind &&
      other.kmh == kmh &&
      other.conditional == conditional;

  @override
  int get hashCode => Object.hash(kind, kmh, conditional);

  @override
  String toString() => switch (kind) {
        SpeedLimitKind.value => '$kmh km/h${conditional ? ' (conditional)' : ''}',
        SpeedLimitKind.none => 'no limit',
        SpeedLimitKind.unknown => 'unknown',
      };
}

const double _kmPerMile = 1.609344;
final RegExp _plain = RegExp(r'^(\d{1,3})(?:\s*km/?h)?$');
final RegExp _mph = RegExp(r'^(\d{1,3})\s*mph$');
final RegExp _zone = RegExp(r'^[a-z]{2}:zone:?(\d{2})$');

/// Reads an OSM `maxspeed` value. Anything not understood is unknown, never a
/// guess. Only German implicit values are known.
SpeedLimit parseMaxSpeed(String? raw) {
  final v = raw?.trim().toLowerCase();
  if (v == null || v.isEmpty) return SpeedLimit.unknown;
  switch (v) {
    case 'none':
    case 'de:motorway':
      return SpeedLimit.none;
    case 'walk':
    case 'de:living_street':
      return const SpeedLimit.kmh(7);
    case 'de:urban':
      return const SpeedLimit.kmh(50);
    case 'de:rural':
      return const SpeedLimit.kmh(100);
  }
  final zone = _zone.firstMatch(v);
  if (zone != null && v.startsWith('de:')) return _valid(int.parse(zone.group(1)!));
  final plain = _plain.firstMatch(v);
  if (plain != null) return _valid(int.parse(plain.group(1)!));
  final mph = _mph.firstMatch(v);
  if (mph != null) return _valid((int.parse(mph.group(1)!) * _kmPerMile).round());
  return SpeedLimit.unknown;
}

SpeedLimit _valid(int kmh) =>
    kmh >= 5 && kmh <= 200 ? SpeedLimit.kmh(kmh) : SpeedLimit.unknown;
