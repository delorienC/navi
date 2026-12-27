import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/listen_choice.dart';
import 'package:navi/logic/listen_health.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/voice_service.dart';
import 'package:navi/texts_mic.dart';
import 'package:navi/widgets/mic_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';

void main() {
  test('silence on the normal way is no reason to change once it understood something', () {
    final c = ListenChoice()..heard();
    for (var i = 0; i < 100; i++) {
      c
        ..begins()
        ..quiet();
    }
    expect(c.onDevice, isFalse);
  });

  test('a normal way that never delivers a word is left after twelve listenings', () {
    final c = ListenChoice();
    for (var i = 1; i < ListenChoice.quietWhenProven; i++) {
      c.quiet();
      expect(c.onDevice, isFalse);
    }
    c.quiet();
    expect(c.onDevice, isTrue);
  });

  test('ending without word or error, and a crashing recogniser, count as silent', () {
    final ends = ListenChoice()
      ..failed('error_network')
      ..begins()
      ..begins();
    expect(ends.onDevice, isTrue);
    ends.begins();
    expect(ends.onDevice, isFalse);
    final crashes = ListenChoice()..heard();
    for (var i = 0; i < ListenChoice.quietWhenProven; i++) {
      crashes.failed('error_client');
    }
    expect(crashes.onDevice, isTrue);
  });

  test('a device that understood something is kept through silence', () {
    final c = ListenChoice()
      ..failed('error_network')
      ..heard();
    for (var i = 1; i < ListenChoice.quietWhenProven; i++) {
      c.quiet();
      expect(c.onDevice, isTrue);
    }
  });

  test('three failures in a row are told, one listening ends it', () {
    final h = ListenHealth()
      ..failed('error_busy')
      ..failed('error_busy');
    expect(h.trouble, isNull);
    h.failed('error_busy');
    expect(h.trouble, MicTrouble.noAnswer);
    h.worked();
    expect(h.trouble, isNull);
    h
      ..failed('error_network')
      ..failed('error_language_unavailable')
      ..failed('error_language_unavailable');
    expect(h.trouble, MicTrouble.noNetwork);
  });

  test('waiting for the end of a spoken text fits its length', () {
    expect(VoiceService.longest('Mikrofon an'), lessThan(const Duration(seconds: 4)));
    expect(VoiceService.longest('x' * 500), const Duration(seconds: 20));
  });

  testWidgets('a deaf microphone does not claim to listen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final c = NaviController();
    final speech = FakeSpeech();
    final mic = VoiceControl(listener: speech, actions: DriveActions(c), say: (_) {});
    await mic.enable();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MicStatus(mic: mic),
              MicPills(mic: mic),
            ],
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Mikrofon hört zu'), findsOneWidget);
    speech.onTrouble!(MicTrouble.noAnswer, 'error_busy');
    await tester.pumpAndSettle();
    expect(find.text(MicTexts.deafNoAnswer), findsOneWidget);
    expect(find.bySemanticsLabel(MicTexts.deafState), findsOneWidget);
    speech.onTrouble!(null, '');
    await tester.pumpAndSettle();
    expect(find.text(MicTexts.deafNoAnswer), findsNothing);
    mic.dispose();
    c.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
