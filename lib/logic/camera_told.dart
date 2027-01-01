import '../services/sign_reader/sign_plate.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../texts_camera.dart';
import 'camera_entry.dart';
import 'seen_signs.dart';
import 'sign_sightings.dart';

/// "Alle Schilder anzeigen", to test the camera on a road that is known already: also
/// tells of signs that are saved or that were not put in.
class CameraTold {
  /// The same sign is not told again so soon: it stands on both sides, or is read twice.
  static const again = Duration(seconds: 30);

  final DateTime Function() _now;
  final void Function(String text, Seen what, {required bool known}) _tell;
  CameraTold(this._now, this._tell);

  bool on = false;
  final _last = <(Seen, SignPlate?), DateTime>{};

  /// What became of [sign]. One that was put in or asked about has its own banner.
  void noted(SignSighting sign, SeenAs how) {
    final what = sign.what!, key = (what, sign.plate), now = _now(), last = _last[key];
    if (last != null && now.difference(last) < again) return;
    _last[key] = now;
    if (!on || how == SeenAs.entered || how == SeenAs.asked) return;
    final name = seenName(what, sign.plate);
    final known = how == SeenAs.known;
    _tell(known ? CameraTexts.known(name) : CameraTexts.notEntered(name), what, known: known);
  }
}
