import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/listen_choice.dart';

void main() {
  test('starts on the device', () {
    expect(ListenChoice().onDevice, isTrue);
  });

  test('short disturbances stay on the device', () {
    expect((ListenChoice()..failed('error_client')).onDevice, isTrue); // one alone
    final c = ListenChoice()..heard(); // several, where it has worked before
    for (final e in ['error_busy', 'error_client', 'error_audio_error', 'error_unknown (5)', 'error_retry']) {
      expect(c.failed(e), ListenReaction.retry, reason: e);
      expect(c.onDevice, isTrue, reason: e);
    }
  });

  test('a missing language pack switches to the network', () {
    final c = ListenChoice();
    expect(c.failed('error_language_unavailable'), ListenReaction.retry);
    expect(c.onDevice, isFalse);
    expect(ListenChoice().failed('error_language_not_supported'), ListenReaction.retry);
  });

  test('network errors try the device again', () {
    final c = ListenChoice()..failed('error_language_unavailable');
    expect(c.onDevice, isFalse);
    expect(c.failed('error_network'), ListenReaction.retry);
    expect(c.onDevice, isTrue);
    c.failed('error_language_unavailable');
    c.failed('error_server_disconnected');
    expect(c.onDevice, isTrue);
  });

  test('without permission it stops, nothing else stops it', () {
    expect(ListenChoice().failed('error_permission'), ListenReaction.giveUp);
    final c = ListenChoice();
    for (var i = 0; i < 100; i++) {
      expect(c.failed('error_network_timeout'), ListenReaction.retry);
    }
  });
}
