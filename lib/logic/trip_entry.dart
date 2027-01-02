import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../services/sign_reader/sign_view.dart' show SignBox;
import 'sign_extra.dart';
import 'sign_reading.dart';
import 'trip_what.dart';

export 'trip_what.dart';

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

  /// The names of the small picture of the sign and of the whole photo; gone after a week.
  final String? picture, photo;

  /// Where the sign is in the whole photo.
  final SignBox? box;

  /// What the camera has read, null for what it did not put in.
  final SignReading? reading;

  /// What the driver has added: what else stands below the sign.
  final SignExtra? extra;

  /// What the driver said the sign shows; null while it is what was read or put in.
  final TripWhat? shows;

  /// The way driven past the place, to draw it; empty while unknown.
  final List<LatLng> way;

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
    this.photo,
    this.box,
    this.reading,
    this.extra,
    this.shows,
    this.way = const [],
  });

  bool get hasPicture => picture != null || photo != null;

  /// The driver shall look at it: a plate was there and nobody knows what it says.
  bool get plateUnread => !checked && extra == null && (reading?.unread ?? false);

  TripEntry copyWith({
    int? id,
    String? ref,
    LatLng? at,
    bool? checked,
    int? sign,
    SignExtra? extra,
    List<LatLng>? way,
    bool noPicture = false,
  }) => TripEntry(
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
    picture: noPicture ? null : picture,
    photo: noPicture ? null : photo,
    box: box,
    reading: reading,
    extra: extra ?? this.extra,
    shows: shows,
    way: way ?? this.way,
  );

  /// The same place and time, now [what] with its data at [ref], and checked.
  TripEntry become(TripWhat what, {String? ref, LatLng? at, SignExtra? extra, bool aside = false}) => TripEntry(
    id: id,
    kind: aside ? TripKind.aside : what.kind,
    at: at ?? this.at,
    bearing: bearing,
    when: when,
    ref: ref,
    sign: what.limit,
    townStart: what.townStart,
    heard: heard,
    tapped: tapped,
    checked: true,
    picture: picture,
    photo: photo,
    box: box,
    reading: reading,
    extra: extra ?? this.extra,
    shows: what,
    way: way,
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
    'photo': ?photo,
    if (box case (:final x, :final y, :final r)?)
      'box': [
        for (final n in [x, y, r]) (n * 1e4).round(),
      ],
    'read': ?reading?.toJson(),
    'extra': ?extra?.toJson(),
    'shows': ?shows?.toJson(),
    if (way.isNotEmpty)
      'way': [
        for (final p in way) ...[(p.latitude * 1e6).round(), (p.longitude * 1e6).round()],
      ],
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
        photo: m['photo'] as String?,
        box: switch (m['box']) {
          [final int x, final int y, final int r] => (x: x / 1e4, y: y / 1e4, r: r / 1e4),
          _ => null,
        },
        reading: SignReading.fromJson(m['read']),
        extra: SignExtra.fromJson(m['extra']),
        shows: TripWhat.fromJson(m['shows']),
        way: _way(m['way']),
        saved: [...?(m['saved'] as List?)?.cast<String>()],
      );
    } catch (_) {
      // a broken saved entry is left out
      return null;
    }
  }

  static List<LatLng> _way(Object? v) {
    if (v is! List) return const [];
    final n = v.cast<int>();
    return [for (var i = 0; i + 1 < n.length; i += 2) LatLng(n[i] / 1e6, n[i + 1] / 1e6)];
  }
}
