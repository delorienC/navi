import 'package:latlong2/latlong.dart';

import 'trip_entry.dart';

export 'trip_what.dart';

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
  bool get plain => !stale && !entry.kind.question && what.kind != TripKind.unclear && !entry.plateUnread;

  int get id => entry.id;
  bool get checked => entry.checked;
  bool get movable => !noted && entry.kind != TripKind.aside;

  /// Something may stand below it that the driver can add: not while it is asked whether
  /// the sign counts at all.
  bool get completable =>
      !stale &&
      !noted &&
      const {TripKind.sign, TripKind.limit}.contains(what.kind) &&
      (entry.kind != TripKind.asked || checked);
}
