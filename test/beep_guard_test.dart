import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/listen_backoff.dart';
import 'package:navi/services/beep_guard.dart';

class _Muter implements BeepMuter {
  final calls = <String>[];
  @override
  Future<void> mute() async => calls.add('mute');
  @override
  Future<void> unmute() async => calls.add('unmute');
}

void main() {
  group('ListenBackoff', () {
    test('failures wait 1, 2, 5, then 10 seconds and stay there', () {
      final b = ListenBackoff();
      expect([for (var i = 0; i < 6; i++) b.failed().inSeconds], [1, 2, 5, 10, 10, 10]);
    });

    test('a recognised sentence starts it over', () {
      final b = ListenBackoff();
      b.failed();
      b.failed();
      b.reset();
      expect(b.failed(), const Duration(seconds: 1));
    });

    test('a normal end goes on soon, a failure never at the 0.4 s pace', () {
      expect(ListenBackoff.afterNormalEnd, const Duration(milliseconds: 400));
      expect(ListenBackoff.steps.first, greaterThan(ListenBackoff.afterNormalEnd));
    });
  });

  group('BeepGuard', () {
    test('mutes around the start and gives the sound back after 400 ms', () {
      fakeAsync((async) {
        final m = _Muter();
        final g = BeepGuard(m, () => false);
        var started = false;
        g.around(() async => started = true);
        async.flushMicrotasks();
        expect(started, isTrue);
        expect(m.calls, ['mute']);
        async.elapse(const Duration(milliseconds: 399));
        expect(m.calls, ['mute']);
        async.elapse(const Duration(milliseconds: 2));
        expect(m.calls, ['mute', 'unmute']);
      });
    });

    test('never mutes while the voice speaks: it waits, then mutes', () {
      fakeAsync((async) {
        final m = _Muter();
        var speaking = true;
        final g = BeepGuard(m, () => speaking);
        var started = false;
        g.around(() async => started = true);
        async.elapse(const Duration(seconds: 3));
        expect(m.calls, isEmpty);
        expect(started, isFalse);
        speaking = false;
        async.elapse(const Duration(milliseconds: 250));
        expect(started, isTrue);
        expect(m.calls, ['mute']);
      });
    });

    test('release before a text gives the sound back at once', () {
      fakeAsync((async) {
        final m = _Muter();
        final g = BeepGuard(m, () => false);
        g.around(() async {});
        async.flushMicrotasks();
        g.release(); // what VoiceService.beforeSpeak calls
        async.flushMicrotasks();
        expect(m.calls, ['mute', 'unmute']);
        async.elapse(const Duration(seconds: 1));
        expect(m.calls, ['mute', 'unmute']); // not twice
        expect(g.muted, isFalse);
      });
    });

    test('close during the wait starts nothing and leaves nothing muted', () {
      fakeAsync((async) {
        final m = _Muter();
        var speaking = true;
        final g = BeepGuard(m, () => speaking);
        var started = false;
        bool? result;
        g.around(() async => started = true).then((r) => result = r);
        async.elapse(const Duration(seconds: 1));
        g.close();
        speaking = false;
        async.elapse(const Duration(seconds: 1));
        expect(started, isFalse);
        expect(result, isFalse);
        expect(m.calls, isEmpty);
      });
    });

    test('a start that throws still releases the sound', () {
      fakeAsync((async) {
        final m = _Muter();
        final g = BeepGuard(m, () => false);
        g.around(() async => throw StateError('x')).catchError((_) => false);
        async.elapse(const Duration(seconds: 1));
        expect(m.calls, ['mute', 'unmute']);
      });
    });
  });
}
