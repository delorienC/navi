import 'dart:convert';

import 'package:latlong2/latlong.dart';

/// What the driver put in.
enum TripKind { sign, limit, town, works, unclear }

/// One input of a drive, kept until it is checked. It only points at the data
/// ([ref], [when]); what is shown and changed is the data itself.
class TripEntry {
  final int id;
  final TripKind kind;

  /// The id of the road sign or of the roadworks; null while only noted.
  final String? ref;

  /// The limit sign tapped (0 lifts it).
  final int? sign;

  /// "Ortschaft" (true) or "Ortschaft Ende".
  final bool townStart;

  final LatLng at;
  final double? bearing;
  final DateTime when;

  /// What was heard, for [TripKind.unclear].
  final String? heard;

  final bool checked;

  const TripEntry({
    required this.id,
    required this.kind,
    required this.at,
    required this.when,
    this.bearing,
    this.ref,
    this.sign,
    this.townStart = false,
    this.heard,
    this.checked = false,
  });

  TripEntry copyWith({int? id, String? ref, LatLng? at, bool? checked, int? sign}) => TripEntry(
      id: id ?? this.id,
      kind: kind,
      at: at ?? this.at,
      when: when,
      bearing: bearing,
      ref: ref ?? this.ref,
      sign: sign ?? this.sign,
      townStart: townStart,
      heard: heard,
      checked: checked ?? this.checked);

  String encode() => jsonEncode({
        'id': id,
        'kind': kind.name,
        'lat': at.latitude,
        'lon': at.longitude,
        't': when.millisecondsSinceEpoch,
        'bearing': ?bearing,
        'ref': ?ref,
        'sign': ?sign,
        if (townStart) 'start': true,
        'heard': ?heard,
        if (checked) 'ok': true,
      });

  /// Null for a broken entry.
  static TripEntry? decode(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final kind = TripKind.values.asNameMap()[m['kind']];
      if (kind == null) return null;
      return TripEntry(
        id: m['id'] as int,
        kind: kind,
        at: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
        when: DateTime.fromMillisecondsSinceEpoch(m['t'] as int),
        bearing: (m['bearing'] as num?)?.toDouble(),
        ref: m['ref'] as String?,
        sign: m['sign'] as int?,
        townStart: m['start'] == true,
        heard: m['heard'] as String?,
        checked: m['ok'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}
