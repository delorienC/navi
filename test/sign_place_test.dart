import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/voice_command.dart';

const _both = ReportSigns([SignKind.trafficLight, SignKind.priorityRoad]);

void main() {
  test('metres written without a space', () {
    expect(parseVoiceCommand('minus 50m'), const SetBack(null, 50));
    expect(parseVoiceCommand('-50m'), const SetBack(null, 50));
    expect(parseVoiceCommand('Schild Ampel Vorfahrtsstraße minus 50m'), const SetBack(_both, 50));
    expect(parseVoiceCommand('Tempo 80 minus 100m'), const SetBack(SetLimit(80), 100));
    expect(parseVoiceCommand('Tempo 80 für 2km'), const Lasting(SetLimit(80), 2000));
  });

  test('"Vorfahrtsstraße" written in pieces', () {
    for (final road in [
      'Vorfahrt Straße',
      'Vorfahrts Straße',
      'vor Fahrtstraße',
      'vor Fahrt Straße',
      'Vorfahrtstrasse',
    ]) {
      expect(parseVoiceCommand('Schild Ampel $road'), _both, reason: road);
    }
    expect(parseVoiceCommand('Schild Vorfahrt'), const ReportSigns([SignKind.priority]));
  });
}
