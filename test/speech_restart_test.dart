import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/listen_turn.dart';
import 'package:navi/services/beep_guard.dart';
import 'package:navi/services/speech_listener.dart';
import 'package:speech_to_text/speech_to_text.dart';

class _NoBeep implements BeepMuter {
  @override
  Future<void> mute() async {}
  @override
  Future<void> unmute() async {}
}

/// The recogniser of an Android phone behind the speech_to_text plugin, as the
/// trip logs show it: after "stop" it says "done" at once but answers only
/// [answersAfter] later. Whoever starts before that gets "error_client", and a
/// late answer makes the plugin believe that nothing listens while the phone does.
class _Phone {
  static const _channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
  final FakeAsync async;
  Duration answersAfter = const Duration(milliseconds: 120);
  bool answers = true;
  bool _listening = false; // what the plugin believes
  int? _session; // what the phone does
  int _count = 0, refused = 0;
  Duration heard = Duration.zero;
  Duration? _since;

  _Phone(this.async) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, _call);
  }

  Future<Object?> _call(MethodCall c) async {
    switch (c.method) {
      case 'listen':
        if (_listening) return false;
        _listening = true;
        _tell('notifyStatus', 'listening');
        if (_session != null) {
          refused++;
          async.run((_) => Future<void>.delayed(const Duration(milliseconds: 5), () => _error('error_client')));
        } else {
          _session = ++_count;
          _since = async.elapsed;
        }
      case 'stop':
        if (!_listening) return false;
        final mine = _session;
        _end();
        if (answers) Future<void>.delayed(answersAfter, () => _finish(mine));
      case 'cancel':
        if (!_listening) return false;
        _finishQuietly();
        _end();
    }
    return true;
  }

  void _finishQuietly() {
    if (_since != null) heard += async.elapsed - _since!;
    _since = null;
    _session = null;
  }

  void _finish(int? session) {
    if (session == null || _session != session) return;
    _finishQuietly();
    _error('error_no_match');
  }

  void _error(String name) {
    _tell('notifyError', jsonEncode({'errorMsg': name, 'permanent': true}));
    if (_listening) _end();
  }

  void _end() {
    _listening = false;
    _tell('notifyStatus', 'notListening');
    _tell('notifyStatus', 'doneNoResult');
  }

  void _tell(String method, String what) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, what)),
        (_) {},
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Ten quiet minutes; the share of them in which the phone listened.
  double share(void Function(_Phone phone) set, void Function(_Phone phone) check) {
    late double result;
    fakeAsync((async) {
      final phone = _Phone(async);
      set(phone);
      final listener = PlatformSpeechListener(
        muter: _NoBeep(),
        recogniser: SpeechToText.withMethodChannel(),
        now: () => DateTime(2026).add(async.elapsed),
      );
      listener.start(onSentence: (_, {alternates = const []}) {}, onHearing: (_) {}, onFailure: () {});
      async.elapse(const Duration(minutes: 10));
      result = phone.heard.inMilliseconds / const Duration(minutes: 10).inMilliseconds;
      check(phone);
      listener.stop();
      async.elapse(const Duration(seconds: 5));
    });
    return result;
  }

  test('waits for the answer of the last listening: no start is refused', () {
    for (final ms in [60, 160, 300, 540]) {
      final s = share(
        (p) => p.answersAfter = Duration(milliseconds: ms),
        (p) => expect(p.refused, 0, reason: '$ms ms'),
      );
      expect(s, greaterThan(0.92), reason: '$ms ms');
    }
  });

  test('an answer that comes much too late costs seconds, not a minute', () {
    expect(share((p) => p.answersAfter = const Duration(milliseconds: 1500), (_) {}), greaterThan(0.75));
  });

  test('a recogniser that never answers is cleared', () {
    expect(share((p) => p.answers = false, (_) {}), greaterThan(0.75));
  });

  test('refusals: short pauses, then a clearing start, a real listening ends the count', () {
    var now = DateTime(2026);
    final turn = ListenTurn(now: () => now);
    expect(turn.begins(), isFalse);
    expect(turn.refused(), ListenTurn.busySteps[0]);
    expect(turn.begins(), isFalse);
    expect(turn.refused(), ListenTurn.busySteps[1]);
    expect(turn.begins(), isTrue, reason: 'stuck: this start only clears');
    expect(turn.begins(), isFalse, reason: 'the next one is real');
    turn.refused();
    expect(turn.failing, isFalse);
    turn.refused();
    expect(turn.failing, isTrue);
    now = now.add(const Duration(seconds: 1));
    expect(turn.quiet(), isFalse, reason: 'over at once: no real listening');
    expect(turn.failing, isTrue);
    turn.begins();
    now = now.add(const Duration(seconds: 10));
    expect(turn.quiet(), isTrue);
    expect(turn.failing, isFalse);
  });
}
