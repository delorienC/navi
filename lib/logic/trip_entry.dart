import 'dart:convert';

import 'package:latlong2/latlong.dart';

/// What the driver put in.
enum TripKind {
  sign,
  limit,
  town,
  works,
  unclear,

  /// A limit the camera has read that may only be for those who turn off: not put in.
  asked,

  /// Saved roadworks that were deleted because the camera did not see them any more.
  gone;

  /// Asked with an answer of its own, not "Stimmt".
  bool get question => this == asked || this == gone;
}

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

  /// What was heard, null if it was not spoken.
  final String? heard;

  /// Put in with a tap.
  final bool tapped;

  final bool checked;

  /// For [TripKind.gone]: the roadworks and the stretches of their limit, to bring them back.
  final List<String> saved;

  /// The name of the small picture of the sign; gone once it is checked.
  final String? picture;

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
    this.tapped = false,
    this.checked = false,
    this.saved = const [],
    this.picture,
  });

  TripEntry copyWith({int? id, String? ref, LatLng? at, bool? checked, int? sign, bool noPicture = false}) => TripEntry(
    id: id ?? this.id,
    kind: kind,
    at: at ?? this.at,
    when: when,
    bearing: bearing,
    ref: ref ?? this.ref,
    sign: sign ?? this.sign,
    townStart: townStart,
    heard: heard,
    tapped: tapped,
    checked: checked ?? this.checked,
    saved: saved,
    picture: noPicture || (checked ?? this.checked) ? null : picture,
  );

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
    if (tapped) 'tap': true,
    if (checked) 'ok': true,
    if (saved.isNotEmpty) 'saved': saved,
    'pic': ?picture,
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
        tapped: m['tap'] == true,
        checked: m['ok'] == true,
        picture: m['pic'] as String?,
        saved: [...?(m['saved'] as List?)?.cast<String>()],
      );
    } catch (_) {
      // a broken saved entry is left out
      return null;
    }
  }
}
