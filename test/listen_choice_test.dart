import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/listen_choice.dart';

void main() {
  test('starts with the normal recognition, also after switching on again', () {
    expect(ListenChoice().onDevice, isFalse);
    final c = ListenChoice()..failed('error_network');
    expect(c.onDevice, isTrue);
    c.reset();
    expect(c.onDevice, isFalse);
  });

  test('short disturbances do not change the way', () {
    final c = ListenChoice();
    for (final e in ['error_busy', 'error_client', 'error_audio_error', 'error_unknown (5)', 'error_retry']) {
      expect(c.failed(e), ListenReaction.retry, reason: e);
      expect(c.onDevice, isFalse, reason: e);
    }
  });

  test('without network the device takes over, after a minute the network is tried again', () {
    for (final error in ['error_network', 'error_network_timeout', 'error_server_disconnected']) {
      var now = DateTime(2026, 12, 24, 5);
      final c = ListenChoice(now: () => now)..begins();
      expect(c.failed(error), ListenReaction.retry);
      expect(c.onDevice, isTrue, reason: error);
      c.heard(); // the language pack works
      now = now.add(const Duration(seconds: 59));
      c.begins();
      expect(c.onDevice, isTrue);
      now = now.add(const Duration(seconds: 1));
      c.begins();
      expect(c.onDevice, isFalse, reason: error);
    }
  });

  test('a device that hears nothing is left after two listenings', () {
    final c = ListenChoice()
      ..failed('error_network')
      ..quiet();
    expect(c.onDevice, isTrue);
    c.quiet();
    expect(c.onDevice, isFalse);
  });

  test('a missing language pack leads back to the normal way', () {
    for (final error in ['error_language_unavailable', 'error_language_not_supported']) {
      final c = ListenChoice()..failed('error_network');
      expect(c.failed(error), ListenReaction.retry);
      expect(c.onDevice, isFalse);
      for (var i = 0; i < 30; i++) {
        c.quiet();
      }
      expect(c.onDevice, isFalse, reason: 'silence never leads to a missing pack');
    }
  });

  test('without permission it stops, nothing else stops it', () {
    expect(ListenChoice().failed('error_permission'), ListenReaction.giveUp);
    final c = ListenChoice();
    for (var i = 0; i < 100; i++) {
      expect(c.failed('error_network_timeout'), ListenReaction.retry);
    }
  });
}
