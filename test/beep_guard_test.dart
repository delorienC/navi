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

    test('a normal end goes on soon, a failure never at the 0.15 s pace', () {
      expect(ListenBackoff.afterNormalEnd, const Duration(milliseconds: 150));
      expect(ListenBackoff.steps.first, greaterThan(ListenBackoff.afterNormalEnd));
    });
  });

  test('few gaps in the listening: long waits for words, quick restart when nobody spoke', () {
    expect(ListenBackoff.pauseFor, greaterThanOrEqualTo(const Duration(seconds: 8)));
    expect(ListenBackoff.afterQuiet, lessThanOrEqualTo(const Duration(milliseconds: 150)));
  });

  group('BeepGuard', () {
    test('stays muted while listening, also over restarts, until the microphone goes off', () {
      fakeAsync((async) {
        final m = _Muter();
        final g = BeepGuard(m, () => false);
        var starts = 0;
        g.around(() async => starts++);
        async.elapse(const Duration(seconds: 5)); // the "nothing heard" beep comes here
        expect(m.calls, ['mute']);
        g.around(() async => starts++);
        async.elapse(const Duration(seconds: 5));
        expect(starts, 2);
        expect(m.calls.where((c) => c == 'unmute'), isEmpty);
        expect(g.muted, isTrue);
        g.close();
        async.flushMicrotasks();
        expect(m.calls.last, 'unmute');
        expect(g.muted, isFalse);
      });
    });

    test('never starts while the voice speaks: it waits, then mutes', () {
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

    test('a start that throws leaves it muted until close, then gives it back', () {
      fakeAsync((async) {
        final m = _Muter();
        final g = BeepGuard(m, () => false);
        g.around(() async => throw StateError('x')).catchError((_) => false);
        async.elapse(const Duration(seconds: 1));
        expect(m.calls, ['mute']);
        g.close();
        async.flushMicrotasks();
        expect(m.calls, ['mute', 'unmute']);
      });
    });
  });
}
