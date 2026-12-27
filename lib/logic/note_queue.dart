import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'drive_notes.dart';

/// A note that could not be sent yet. It lives on the phone until it is sent,
/// rejected or too old.
class QueuedNote {
  final NoteKind kind;
  final LatLng position;
  final String text;
  final DateTime queuedAt;

  const QueuedNote({required this.kind, required this.position, required this.text, required this.queuedAt});

  String encode() => jsonEncode({
        'kind': kind.name,
        'lat': position.latitude,
        'lon': position.longitude,
        'text': text,
        'at': queuedAt.millisecondsSinceEpoch,
      });

  /// Null if [raw] is not a note.
  static QueuedNote? decode(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final kind = NoteKind.values.where((k) => k.name == m['kind']).firstOrNull;
      if (kind == null) return null;
      return QueuedNote(
        kind: kind,
        position: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
        text: m['text'] as String,
        queuedAt: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
      );
    } catch (_) { // a broken saved note is left out
      return null;
    }
  }

  /// The same place of the same kind: only one of them is sent.
  bool samePlaceAs(NoteKind otherKind, LatLng at) =>
      kind == otherKind && distanceMeters(position, at) < noteSamePlace;
}
