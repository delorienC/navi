/// What the plate below a sign can say, in the order of android/app/src/main/cpp/sign_types.h.
enum PlateKind {
  none,

  /// "↑ 2 km ↑": the sign holds that far.
  length,

  /// "200 m": what the sign tells of begins that far ahead.
  distance,

  /// "22 – 6 h".
  hours,

  /// "bei Nässe".
  wet,

  /// Only for lorries.
  lorries,

  /// Anything else.
  other,

  /// An arrow to the left or to the right: for those who turn off there.
  left,
  right,
}

/// The plate below a sign: [value] is the metres, or for the hours from * 100 + to.
typedef SignPlate = ({PlateKind kind, int value});

/// A plate as the reader numbers it, null for a sign whose plate was not looked at.
SignPlate? plateFrom(double number) {
  final n = number.round(), kind = n ~/ 100000;
  return n < 0 || kind >= PlateKind.values.length ? null : (kind: PlateKind.values[kind], value: n % 100000);
}

/// The most likely plate of a sign, from all pictures of it.
class PlateVotes {
  final _for = <SignPlate, double>{};
  final _times = <SignPlate, int>{};

  /// [diameter]: how large (pixels) the sign was; from far away little can be read.
  void add(SignPlate plate, double sure, double diameter) {
    _for[plate] = (_for[plate] ?? 0) + sure * sure * (diameter / 80).clamp(.2, 1);
    _times[plate] = (_times[plate] ?? 0) + 1;
  }

  /// There is a plate, but nobody knows what it says.
  bool get unread {
    if (best != null) return false;
    var some = 0.0, none = 0.0;
    _for.forEach((plate, sure) => plate.kind == PlateKind.none ? none += sure : some += sure);
    return _times.values.fold(0, (a, b) => a + b) >= 2 && some > none;
  }

  /// Null if there is none, or if the pictures do not agree. From far away a plate is often
  /// not seen or not read: that speaks less against it than another reading does.
  SignPlate? get best {
    final said = _for.entries.where((e) => !_silent.contains(e.key.kind));
    if (said.isEmpty) return null;
    final most = said.reduce((a, b) => b.value > a.value ? b : a);
    final against = _for.entries.fold(0.0, (s, e) {
      return e.key == most.key ? s : s + e.value * (_silent.contains(e.key.kind) ? _silence : 1);
    });
    final sure = most.value >= _enough && _times[most.key]! >= 2 && against <= most.value * .6;
    return sure ? most.key : null;
  }

  static const _silent = {PlateKind.none, PlateKind.other}, _silence = .35, _enough = .7;
}
