import 'dart:convert';
import 'dart:typed_data';

import '../services/sign_pictures.dart';
import '../services/training_folder.dart';
import 'trip_entry.dart';

export '../services/training_folder.dart';

/// Photos of signs with what the camera has read and what the driver answered, to train
/// the reader with. Only while the driver has switched it on; neither place nor time.
class TrainingShots {
  final SignPictures _pictures;
  final TrainingFolder _folder;
  TrainingShots(this._pictures, this._folder);

  bool _on = false;
  Future<void> _running = Future.value();

  /// Switched off, all is deleted there.
  Future<void> use(bool on, List<TripEntry> entries) {
    _on = on;
    return _hold(entries);
  }

  /// [entries] have changed: new ones are added, those that are gone are deleted.
  Future<void> sync(List<TripEntry> entries) => _on ? _hold(entries) : Future.value();

  Future<void> _hold(List<TripEntry> entries) => _running = _running
      .then((_) {
        final texts = <String, String>{}, pictures = <String, Future<Uint8List?> Function()>{};
        for (final e in _on ? entries : const <TripEntry>[]) {
          final name = e.photo ?? e.picture;
          if (!e.checked || name == null) continue;
          texts['$name.json'] = about(e);
          if (e.photo case final photo?) pictures['$name.jpg'] = () => _pictures.read(photo);
          if (e.picture case final cut?) pictures['$name.png'] = () => _pictures.read(cut);
        }
        return _folder.hold(texts, pictures);
      })
      .catchError((Object _) {}); // without it nothing is missing on the road

  /// What was read on the sign, and what the driver says stands there.
  static String about(TripEntry e) => jsonEncode({
    'read': ?e.reading?.toJson(),
    'answer': ?e.shows?.toJson(), // missing: it was read rightly
    'extra': ?e.extra?.toJson(),
    if (e.kind == TripKind.asked || e.kind == TripKind.aside) 'elsewhere': true,
    if (e.box case (:final x, :final y, :final r)?) 'box': [x, y, r],
  });
}
