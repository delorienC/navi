import 'game/sign_kind.dart';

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
  gone,

  /// A sign that is not for this road, as the driver said afterwards: nothing is saved
  /// but what stands below it, see PlateMemory.
  aside;

  /// Asked with an answer of its own, not "Stimmt".
  bool get question => this == asked || this == gone;
}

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

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'sign': ?signKind?.name,
    'limit': ?limit,
    if (townStart) 'start': true,
  };

  /// Null for something this version does not know.
  static TripWhat? fromJson(Object? v) => switch (v) {
    {'kind': 'sign', 'sign': final String sign} when SignKind.values.asNameMap()[sign] != null => TripWhat.sign(
      SignKind.values.byName(sign),
    ),
    {'kind': 'limit', 'limit': final int limit} => TripWhat.limit(limit),
    {'kind': 'town'} => TripWhat.town(start: v['start'] == true),
    {'kind': 'works'} => const TripWhat.works(),
    _ => null,
  };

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
