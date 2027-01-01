import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/voice_command.dart';

/// The recogniser writes "minus" as a dash, also without a space before it.
void main() {
  VoiceCommand back(SignKind kind, int meters) => SetBack(ReportSigns([kind]), meters);

  void all(Map<String, VoiceCommand?> said) => said.forEach((s, want) => expect(parseVoiceCommand(s), want, reason: s));

  test('a dash right after the name of a sign is "minus"', () {
    all({
      'rollsplitt-30': back(SignKind.plateChippings, 30),
      ' Rollsplitt -30': back(SignKind.plateChippings, 30),
      'Rollsplitt–30 m': back(SignKind.plateChippings, 30),
      'goldsplitt-20': back(SignKind.plateChippings, 20),
      'Staugefahr-100': back(SignKind.jamDanger, 100),
      'Unebene Fahrbahn-20 Meter': back(SignKind.unevenRoad, 20),
    });
  });

  test('a dash that belongs to the name or the value stays one', () {
    all({
      'Tempo-50': const SetLimit(50),
      'Tempo-80-20': const SetBack(SetLimit(80), 20),
      'Tempolimit-80 - 20': const SetBack(SetLimit(80), 20),
      'Baustelle-60': const StartRoadworks(60),
      'Zone-30': const ReportSigns([SignKind.zone30]),
      'Zone-30 - 20': back(SignKind.zone30, 20),
      'Tempo-30-Zone': const ReportSigns([SignKind.zone30]),
      'Parkscheibe-2 Stunden': const ReportSigns([SignKind.parkingDisc2h]),
      'Parkscheibe-2 Stunden - 20': back(SignKind.parkingDisc2h, 20),
      'Rollsplitt-800 Meter': const Lasting(ReportSigns([SignKind.plateChippings]), 800),
    });
  });

  test('other words for game, narrow and uneven roads', () {
    all({
      'Wildgefahr': const ReportSigns([SignKind.wildlife]),
      'wildgefahr - 20': back(SignKind.wildlife, 20),
      'Straßenverengung': const ReportSigns([SignKind.narrow]),
      'Strassenverengung-30': back(SignKind.narrow, 30),
      'Straßenverengung rechts': const ReportSigns([SignKind.narrowRight]),
      'Straßenverengung links': const ReportSigns([SignKind.narrowLeft]),
      'Unebenheiten': const ReportSigns([SignKind.unevenRoad]),
      'keine Unebenheiten': const RemoveSign(SignKind.unevenRoad, absent: true),
      'Unebenheiten löschen': const RemoveSign(SignKind.unevenRoad),
    });
  });
}
