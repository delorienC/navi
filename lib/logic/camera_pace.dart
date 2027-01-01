import 'dart:math';

/// What to do when reading the pictures takes too long.
enum PaceStep { restart, restartAndTell }

/// Watches how long the phone takes for each picture. On some drives it took five times as
/// long as on others, until the camera was started anew; signs that stand close behind each
/// other then go by unread.
class CameraPace {
  /// Longer than this (ms) on average is too slow.
  static const slow = 350;

  /// It must be slow for so long; then again, before the driver is told.
  static const settles = Duration(seconds: 10), tells = Duration(seconds: 30);

  /// Not more often than this, and at most so many times on a drive: if a new start does
  /// not help, it only costs pictures.
  static const every = Duration(seconds: 60), most = 3;

  /// How many pictures the average is over, about.
  static const _over = 8;

  double? _mean;
  DateTime? _since, _last;
  int _starts = 0;
  bool _told = false;

  /// The average of the last pictures (ms).
  int get mean => (_mean ?? 0).round();

  /// A new drive.
  void start() {
    _fresh();
    _last = null;
    _starts = 0;
    _told = false;
  }

  void _fresh() => _mean = _since = null;

  /// One picture that took [ms]; what to do now, null for nothing.
  PaceStep? picture(int ms, DateTime now) {
    final mean = _mean = _mean == null ? min(ms, slow).toDouble() : _mean! + (ms - _mean!) / _over;
    if (mean <= slow) {
      _since = null;
      return null;
    }
    final since = _since ??= now, last = _last;
    final tell = _starts > 0 && !_told;
    if (now.difference(since) < (tell ? tells : settles) || _starts >= most) return null;
    if (last != null && now.difference(last) < every) return null;
    _last = now;
    _starts++;
    _told = _told || tell;
    _fresh();
    return tell ? PaceStep.restartAndTell : PaceStep.restart;
  }
}
