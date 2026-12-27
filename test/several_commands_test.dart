import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';

const _noOvertaking = ReportSigns([SignKind.noOvertaking]);

void main() {
  test('a limit, signs and the town in one sentence are all taken, in any order', () {
    const forms = <String, List<VoiceCommand>>{
      'Tempo 70, Schild Überholverbot': [SetLimit(70), _noOvertaking],
      'Tempo 70 Überholverbotsschild': [SetLimit(70), _noOvertaking],
      'Schild Überholverbot Tempo 70': [SetLimit(70), _noOvertaking],
      'Schild Überholverbot Tempo 70 minus 50 Meter': [SetBack(SetLimit(70), 50), SetBack(_noOvertaking, 50)],
      'Tempo 80 für 2 Kilometer Schild Überholverbot': [Lasting(SetLimit(80), 2000), _noOvertaking],
      'Tempo 30 Ortschaft': [StartTown(), SetLimit(30)],
      'Ortschaft Ende Tempo 70': [EndTown(), SetLimit(70)],
      'Überholverbot Tempo 70': [SetLimit(70), _noOvertaking],
      'Kreisverkehr Tempo 30': [
        SetLimit(30),
        ReportSigns([SignKind.roundabout]),
      ],
    };
    forms.forEach((heard, want) => expect(severalCommands(heard), want, reason: heard));
  });

  test('ruts are a sign, and an unknown word does not cost the others', () {
    const uneven = SignKind.unevenRoad;
    expect(severalCommands('Ortschaft Tempo 50 Spurrillen Überholverbot'), const [
      StartTown(),
      SetLimit(50),
      ReportSigns([uneven, SignKind.noOvertaking]),
    ]);
    expect(severalCommands('Ortschaft Tempo 50 Spurwillen Überholverbot'), const [
      StartTown(),
      SetLimit(50),
      _noOvertaking,
    ]);
    expect(severalCommands('Ortschaft Ortschaft minus 200'), const [SetBack(StartTown(), 200)]);
    expect(severalCommands('Ortschaft oder so was Tempo 50'), isNull, reason: 'three unknown words: talk');
    expect(parseVoiceCommand('Ortschaft minus zweihundert'), const SetBack(StartTown(), 200));
  });

  test('one command, or talk, stays what it was', () {
    for (final heard in const [
      'Tempo 70',
      'Schild Ampel, Vorfahrtsstraße',
      'Digitale Anzeige Tempo 80',
      'Schild Stopp Tempo 30 Zone',
      'Tempo 70 Tempo 50',
      'Baustelle Tempo 70',
      'Tempo 80 Uhrzeit 6 bis 22',
      'Tempo 80 minus 20 Meter',
      'Stau Tempo 30',
      'da ist ein Kreisverkehr mit Tempo 30',
      'wir fahren durch einen Ort mit Tempo 30',
      'Schild',
      '',
    ]) {
      expect(severalCommands(heard), isNull, reason: heard);
    }
  });

  test('the next sign after a pause comes alone, not with the one before', () {
    final c = SentenceCollector();
    c.result('Schild Ampel', isFinal: false);
    expect(c.settled(), 'Schild Ampel');
    c.result('Schild Ampel Schild Stopp', isFinal: false);
    expect(c.settled(), 'Schild Stopp');
    c.result('Schild Ampel Schild Stopp Tempo 70 Schild', isFinal: false);
    c.settled();
    c.result('Schild Ampel Schild Stopp Tempo 70 Schild Überholverbot', isFinal: false);
    expect(severalCommands(c.settled()!), const [SetLimit(70), _noOvertaking]);
  });
}
