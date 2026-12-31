import 'package:latlong2/latlong.dart';

import 'game/sign_kind.dart';
import 'trip_entry.dart';

export 'trip_entry.dart' show TripKind;

/// What an entry is, or what it is changed into.
class TripWhat {
  final TripKind kind;
  final SignKind? signKind;

  /// The limit sign; 0 lifts the limit.
  final int? limit;

  final bool townStart;

  const TripWhat.sign(SignKind this.signKind) : kind = TripKind.sign, limit = null, townStart = false;
  const TripWhat.limit(int this.limit) : kind = TripKind.limit, signKind = null, townStart = false;
  const TripWhat.town({required bool start}) : kind = TripKind.town, signKind = null, limit = null, townStart = start;
  const TripWhat.works() : kind = TripKind.works, signKind = null, limit = null, townStart = false;
  const TripWhat.unclear() : kind = TripKind.unclear, signKind = null, limit = null, townStart = false;

  @override
  bool operator ==(Object other) =>
      other is TripWhat &&
      other.kind == kind &&
      other.signKind == signKind &&
      other.limit == limit &&
      other.townStart == townStart;

  @override
  int get hashCode => Object.hash(kind, signKind, limit, townStart);
}

/// An entry as the page shows it: with what and where the data says now.
class TripItem {
  final TripEntry entry;
  final TripWhat what;
  final LatLng at;

  /// Roadworks announced but not placed yet: they can only be deleted.
  final bool noted;

  /// Roadworks of an earlier drive, not confirmed for this many weeks: only
  /// asked about ("Noch da?"); null for an input of the drive.
  final int? weeks;

  const TripItem(this.entry, this.what, this.at, {this.noted = false, this.weeks});

  bool get stale => weeks != null;

  /// "Alle stimmen" is right for it: it was put in, and nothing about it is asked.
  bool get plain => !stale && !entry.kind.question && what.kind != TripKind.unclear;

  int get id => entry.id;
  bool get checked => entry.checked;
  bool get movable => !noted;
}
