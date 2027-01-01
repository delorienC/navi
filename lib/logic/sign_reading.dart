import 'dart:typed_data';

import '../services/sign_reader/seen_sign.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../services/sign_reader/sign_view.dart' show SignBox;

/// What the camera has read on a sign and on the plate below it. [unread]: there was a
/// plate, but not what it says.
class SignReading {
  final Seen what;
  final SignPlate? plate;
  final bool unread;

  const SignReading(this.what, {this.plate, this.unread = false});

  Map<String, Object?> toJson() => {
    'kmh': ?what.kmh,
    'sign': ?what.sign?.name,
    if (plate case (:final kind, :final value)?) 'plate': [kind.name, value],
    if (unread) 'unread': true,
  };

  /// Null for something this version does not know.
  static SignReading? fromJson(Object? v) {
    if (v is! Map) return null;
    final Seen what = (kmh: v['kmh'] as int?, sign: SeenSign.values.asNameMap()[v['sign']]);
    if (what.kmh == null && what.sign == null) return null;
    final plate = switch (v['plate']) {
      [final String kind, final int value] when PlateKind.values.asNameMap()[kind] != null => (
        kind: PlateKind.values.byName(kind),
        value: value,
      ),
      _ => null,
    };
    return SignReading(what, plate: plate, unread: v['unread'] == true);
  }
}

/// What goes with a sign of the camera to the check page: what was read, the small
/// picture (RGBA) and the whole photo (JPEG, comes later; null: there is none) with the
/// place of the sign in it.
typedef SignShot = ({Uint8List? cut, Future<Uint8List?>? photo, SignBox? box, SignReading? reading});
