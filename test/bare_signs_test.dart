import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_game.dart';
import 'package:navi/texts_length.dart';
import 'package:navi/texts_mic.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _bare = {
  'Kreisverkehr': SignKind.roundabout,
  'Kreisel': SignKind.roundabout,
  'Zebrastreifen': SignKind.zebra,
  'Fußgängerüberweg': SignKind.zebra,
  'Bahnübergang': SignKind.railCrossing,
};

void main() {
  test('roundabout, zebra crossing and level crossing count with and without "Schild"', () {
    _bare.forEach((word, kind) {
      for (final heard in [word, '$word hier', '$word bitte', 'Schild $word', '$word Schild']) {
        expect(parseVoiceCommand(heard), ReportSigns([kind]), reason: heard);
      }
      expect(parseVoiceCommand('$word minus 50 Meter'), SetBack(ReportSigns([kind]), 50), reason: word);
      expect(parseVoiceCommand('$word weg'), RemoveSign(kind), reason: word);
    });
    expect(
      parseVoiceCommand('Kreisverkehr, Schild Vorfahrt achten'),
      const ReportSigns([SignKind.roundabout, SignKind.giveWay]),
    );
  });

  test('talk about them does nothing, nor do the turn instructions', () {
    for (final heard in const [
      'da ist ein Kreisverkehr',
      'noch ein Kreisel',
      'der Kreisverkehr',
      'im Kreisverkehr die zweite Ausfahrt nehmen',
      'In den Kreisverkehr einfahren',
      'Kreisverkehr verlassen',
      'Am Kreisverkehr rechts',
      'das ist ein Zebrastreifen',
      'vor dem Bahnübergang links',
      'der Bahnübergang ist zu',
    ]) {
      expect(parseVoiceCommand(heard), isNull, reason: heard);
    }
  });

  test('what Navi shows about them is no command', () {
    for (final kind in _bare.values) {
      for (final said in [
        GameTexts.understood(kind.label),
        GameTexts.lightRemoved(kind.label),
        LengthTexts.banner(kind.label, 500),
        MicTexts.heardBack(kind.label, 50),
      ]) {
        expect(parseVoiceCommand(said), isNull, reason: said);
      }
    }
  });

  test('a "Schild" after a pause adds no second entry', () {
    final c = SentenceCollector();
    c.result('Kreisverkehr', isFinal: false);
    expect(c.settled(), 'Kreisverkehr');
    c.result('Kreisverkehr Schild', isFinal: false);
    expect(parseVoiceCommand(c.settled()!), isNull);
  });

  group('entries from before "Ampel" had its own sign', () {
    String sign(String kind) => jsonEncode({'id': 1, 'kind': kind, 'lat': 50.0, 'lon': 8.0, 'bearing': 90.0});
    String kindOf(String raw) => (jsonDecode(raw) as Map<String, dynamic>)['kind'] as String;

    test('"Schild Ampel" was the lights then and becomes them', () async {
      SharedPreferences.setMockInitialValues({
        'sign_game': jsonEncode({
          'on': true,
          'signs': [sign('trafficLight'), sign('stop')],
          'counted': [],
          'day': '',
          'points': 2,
        }),
      });
      final game = await StorageService().game();
      expect(game.signs.map(kindOf), ['trafficLightHere', 'stop']);
      expect(game.points, 2);
    });

    test('a warning sign noted since then stays one', () async {
      SharedPreferences.setMockInitialValues({});
      final store = StorageService();
      await store.setGame(on: true, signs: [sign('trafficLight')], counted: [], day: '', points: 1);
      expect((await store.game()).signs.map(kindOf), ['trafficLight']);
    });
  });
}
