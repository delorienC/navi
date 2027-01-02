import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_pace.dart';

void main() {
  final start = DateTime(2026);

  /// The steps of a drive whose picture at each second takes [ms]; with their second.
  List<(int, PaceStep)> drive(int seconds, int Function(int second) ms, {CameraPace? pace}) {
    final p = pace ?? (CameraPace()..start());
    return [
      for (var s = 0; s < seconds; s++)
        if (p.picture(ms(s), start.add(Duration(seconds: s))) case final step?) (s, step),
    ];
  }

  test('a quick phone is left alone, also with single slow pictures', () {
    expect(drive(600, (_) => 130), isEmpty);
    expect(drive(600, (s) => s % 10 == 0 ? 900 : 130), isEmpty);
  });

  test('slow for ten seconds: the camera starts anew, without a word', () {
    final got = drive(60, (s) => s < 20 ? 130 : 900);
    expect(got, hasLength(1));
    expect(got.single.$2, PaceStep.restart);
    expect(got.single.$1, inInclusiveRange(30, 36));
  });

  test('that does not help: the driver is told once, and it ends after some tries', () {
    final got = drive(1200, (_) => 900);
    expect([for (final g in got) g.$2], [PaceStep.restart, PaceStep.restartAndTell, PaceStep.restart]);
    expect(got[1].$1 - got[0].$1, greaterThanOrEqualTo(CameraPace.every.inSeconds));
  });

  test('a new drive begins afresh', () {
    final pace = CameraPace()..start();
    drive(1200, (_) => 900, pace: pace);
    expect(drive(30, (_) => 900, pace: pace..start()).single.$2, PaceStep.restart);
  });
}
