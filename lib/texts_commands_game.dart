import 'logic/game/sign_kind.dart';
import 'logic/voice_command.dart';
import 'texts_commands.dart';
import 'texts_game.dart';
import 'texts_length.dart';
import 'texts_signs.dart';

/// The cards of the game mode on the voice command page.
const gameCommandEntries = <CommandEntry>[
  CommandEntry(
    title: GameTexts.pageModeTitle,
    say: GameTexts.pageModeSay,
    alsoSay: GameTexts.pageModeAlso,
    effect: GameTexts.pageModeEffect,
    result: SetGame(true),
  ),
  CommandEntry(
    title: GameTexts.pageSignTitle,
    say: GameTexts.pageSignSay,
    alsoSay: GameTexts.pageSignAlso,
    effect: GameTexts.pageSignEffect,
    result: ReportSigns([SignKind.giveWay]),
  ),
  CommandEntry(
    title: GameTexts.trafficLightHere,
    say: GameTexts.pageLightSay,
    alsoSay: GameTexts.pageLightAlso,
    effect: GameTexts.pageLightEffect,
    result: ReportSigns([SignKind.trafficLightHere]),
  ),
  CommandEntry(
    title: GameTexts.pageBareTitle,
    say: GameTexts.pageBareSay,
    alsoSay: GameTexts.pageBareAlso,
    effect: GameTexts.pageBareEffect,
    result: ReportSigns([SignKind.roundabout]),
  ),
  CommandEntry(
    title: GameTexts.noOvertakingTrucks,
    say: GameTexts.pageTrucksSay,
    alsoSay: GameTexts.pageTrucksAlso,
    effect: GameTexts.pageSavedEffect,
    result: ReportSigns([SignKind.noOvertakingTrucks]),
  ),
  CommandEntry(
    title: SignNames.allEndTitle,
    say: SignNames.allEnd,
    alsoSay: SignNames.allEndAlso,
    effect: SignNames.allEndEffect,
    result: ReportSigns([SignKind.allEnd]),
  ),
  CommandEntry(
    title: GameTexts.digitalSign,
    say: GameTexts.pageDigitalSay,
    alsoSay: GameTexts.pageDigitalAlso,
    effect: GameTexts.pageDigitalEffect,
    result: ReportSigns([SignKind.digitalSign]),
  ),
  CommandEntry(
    title: LengthTexts.signTitle,
    say: LengthTexts.signSay,
    alsoSay: LengthTexts.signAlso,
    effect: LengthTexts.signEffect,
    result: Lasting(ReportSigns([SignKind.wildlife]), 1200),
  ),
  CommandEntry(
    title: GameTexts.pageMovedTitle,
    say: GameTexts.pageMovedSay,
    alsoSay: GameTexts.pageMovedAlso,
    effect: GameTexts.pageMovedEffect,
    result: SetBack(ReportSigns([SignKind.stop]), 100),
  ),
  CommandEntry(
    title: GameTexts.pageRemoveTitle,
    say: GameTexts.pageRemoveSay,
    alsoSay: GameTexts.pageRemoveAlso,
    effect: GameTexts.pageRemoveEffect,
    result: RemoveSign(SignKind.giveWay),
  ),
  CommandEntry(
    title: GameTexts.pageRemoveLastTitle,
    say: GameTexts.pageRemoveLastSay,
    alsoSay: ['Schild weg', 'Schild entfernen', 'altes Schild löschen'],
    effect: GameTexts.pageRemoveLastEffect,
    result: RemoveAnySign(),
  ),
  CommandEntry(
    title: GameTexts.pageAbsentTitle,
    say: GameTexts.pageAbsentSay,
    alsoSay: GameTexts.pageAbsentAlso,
    effect: GameTexts.pageAbsentEffect,
    result: RemoveSign(SignKind.trafficLightHere, absent: true),
  ),
];
