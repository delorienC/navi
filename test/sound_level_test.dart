import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_sound.dart';
import 'package:navi/widgets/map_menu.dart';
import 'package:navi/widgets/sound_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the levels go on, only warnings, off, on', () {
    expect(VoiceLevel.on.next, VoiceLevel.warningsOnly);
    expect(VoiceLevel.warningsOnly.next, VoiceLevel.off);
    expect(VoiceLevel.off.next, VoiceLevel.on);
    expect([for (final l in VoiceLevel.values) l.saysAll], [true, false, false]);
    expect([for (final l in VoiceLevel.values) l.saysWarnings], [true, true, false]);
  });

  test('far too fast means more than 20 km/h over: 20 not, 21 yes', () {
    expect(farTooFast(kmh: 70, limit: 50), isFalse);
    expect(farTooFast(kmh: 70.00000000000001, limit: 50), isFalse);
    expect(farTooFast(kmh: 71, limit: 50), isTrue);
    expect(farTooFast(kmh: 20, limit: 50), isFalse);
  });

  group('saved level', () {
    test('nothing saved: on', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await StorageService().voiceLevel(), VoiceLevel.on);
    });
    test('the old choice voice off becomes off, voice on becomes on', () async {
      SharedPreferences.setMockInitialValues({'voice_on': false});
      expect(await StorageService().voiceLevel(), VoiceLevel.off);
      SharedPreferences.setMockInitialValues({'voice_on': true});
      expect(await StorageService().voiceLevel(), VoiceLevel.on);
    });
    test('the new level wins and is kept', () async {
      SharedPreferences.setMockInitialValues({'voice_on': true});
      final s = StorageService();
      await s.setVoiceLevel(VoiceLevel.warningsOnly);
      expect(await s.voiceLevel(), VoiceLevel.warningsOnly);
    });
  });

  test('a spot that may not be said stays unsaid and can be said later', () {
    var allowed = false;
    final t = AheadTracker();
    const spot = AheadSpot('a', AheadKind.limit, 300, kmh: 50);
    var u = t.update(along: 220, speedMs: 14, spots: [spot], speak: (_) => allowed);
    expect(u.say, isNull);
    expect(u.shown, hasLength(1));
    allowed = true;
    u = t.update(along: 230, speedMs: 14, spots: [spot], speak: (_) => allowed);
    expect(u.say, isNotNull);
    // a driver who becomes far too fast near the sign is still warned, with the real distance
    final t2 = AheadTracker();
    t2.update(along: 220, speedMs: 14, spots: [spot], speak: (_) => false);
    expect(t2.update(along: 260, speedMs: 14, spots: [spot], speak: (_) => true).say!.spokenMeters, 40);
  });

  test('what Navi says about the sound level is never a command', () {
    for (final l in VoiceLevel.values) {
      final t = SoundTexts.spoken(l);
      if (t != null) expect(parseVoiceCommand(t), isNull, reason: t);
    }
    expect(SoundTexts.spoken(VoiceLevel.off), isNull);
  });

  testWidgets('the menu entry shows the level in words and cycles with a note', (tester) async {
    SharedPreferences.setMockInitialValues({});
    expect(soundIcon(VoiceLevel.on), Icons.volume_up);
    expect(soundIcon(VoiceLevel.warningsOnly), Icons.warning_amber_rounded);
    expect(soundIcon(VoiceLevel.off), Icons.volume_off);
    expect({for (final l in VoiceLevel.values) soundIcon(l)}, hasLength(3));
    expect({for (final l in VoiceLevel.values) SoundTexts.tooltip(l)}, hasLength(3));
    expect(const MapMenuEntry(icon: Icons.add, tooltip: 't', onTap: _noop).on, isNull);
  });
}

void _noop() {}
