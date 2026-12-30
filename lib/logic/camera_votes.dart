import '../services/sign_reader/sign_reader.dart';

/// Believes a limit only when it was read in two of the last three pictures.
/// At high speed a sign may be in one picture only: then one that is read
/// clearly and large is enough.
class CameraVotes {
  static const _pictures = 3, _needed = 2;

  /// From this speed on (m/s, 80 km/h) one clear picture counts.
  static const fast = 80 / 3.6;
  static const clearScore = 0.85, clearDiameter = 40;

  final _last = <List<SeenLimit>>[];

  void clear() => _last.clear();

  /// The limits that are sure with this picture.
  List<SeenLimit> add(List<SeenLimit> picture, {required double speed}) {
    _last.add(picture);
    if (_last.length > _pictures) _last.removeAt(0);
    final values = <int>{};
    return [
      for (final limit in picture)
        if (values.add(limit.kmh) &&
            (_last.where((p) => p.any((l) => l.kmh == limit.kmh)).length >= _needed ||
                (speed >= fast && limit.score >= clearScore && limit.diameter >= clearDiameter)))
          limit,
    ];
  }
}
