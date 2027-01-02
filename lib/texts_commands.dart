import 'logic/time_window.dart';
import 'logic/voice_command.dart';
import 'texts_camera.dart';
import 'texts_commands_game.dart';
import 'texts_game.dart';
import 'texts_mic.dart';
import 'texts_length.dart';
import 'texts_signs.dart';
import 'texts_test_call.dart';
import 'texts_town.dart';
import 'texts_voice_ahead.dart';

/// One voice command as the page shows it. [result] is what
/// [parseVoiceCommand] must make of [say] and of every [alsoSay] (a kind of
/// [Advance] or [RoadworksAhead] for "in advance"): the test
/// checks it, so the page and the recognition cannot drift apart.
class CommandEntry {
  final String title;
  final String say;
  final List<String> alsoSay;
  final String effect;
  final VoiceCommand result;

  const CommandEntry({
    required this.title,
    required this.say,
    required this.alsoSay,
    required this.effect,
    required this.result,
  });

  /// Semantics text of the card.
  String get semantics {
    final also = alsoSay.isEmpty ? '' : ' ${CommandTexts.alsoLabel}: ${alsoSay.join(', ')}.';
    return '$title. ${CommandTexts.sayLabel}: $say.$also ${CommandTexts.effectLabel}: $effect';
  }
}

/// Texts of the voice command page.
class CommandTexts {
  static const menuTitle = 'Sprachbefehle';
  static const menuSubtitle = 'Zum Lernen: Das kannst du sagen';
  static const legendButton = 'Alle Sprachbefehle ansehen';
  static const pageTitle = 'Sprachbefehle';
  static const intro = 'Das kannst du sagen, wenn das Mikrofon an ist. Lerne die Befehle in Ruhe, nicht beim Fahren.';
  static const tipsTitle = 'So klappt es';
  static const tips = [
    'Das Tempo geht nur in Zehnerschritten, von 10 bis 130.',
    '„Sperre“, „Stau“ und „Zurück“ sagst du allein, ohne weitere Wörter.',
    'Du kannst „Tempo“ sagen, kurz warten und dann die Zahl nennen, zum Beispiel „80“. Navi wartet ein paar Sekunden auf die Zahl.',
    'Der Befehl steht am Ende. Was du davor sagst, ist egal.',
    'Dein Limit endet von selbst, wenn du abbiegst oder abfährst. Du musst nichts sagen.',
    'Deine Angaben gelten vor der Karte. Die Karte ändert dein Limit nicht.',
    AheadVoiceTexts.pageTip,
    MicTexts.tipSilent,
    MicTexts.tipOffline,
    MicTexts.tipSeveral,
    TownTexts.tipTown,
    TownTexts.tipTownBack,
    ...GameTexts.tips,
  ];
  static const sayLabel = 'Du sagst';
  static const alsoLabel = 'Auch möglich';
  static const effectLabel = 'Dann passiert';
  static const closeButton = 'Schließen';

  /// Undo comes first: that is the one that gets forgotten.
  static const entries = <CommandEntry>[
    CommandEntry(
      title: 'Letzte Eingabe zurücknehmen',
      say: 'Zurück',
      alsoSay: ['Rückgängig', 'Abbrechen', 'Löschen'],
      effect: 'Navi nimmt deine letzte Eingabe zurück. Hast du dich vertan, sag „Zurück“.',
      result: UndoLast(),
    ),
    CommandEntry(
      title: CameraTexts.yesTitle,
      say: 'Ja',
      alsoSay: ['Richtig'],
      effect: CameraTexts.yesEffect,
      result: Answer(true),
    ),
    CommandEntry(
      title: CameraTexts.noTitle,
      say: 'Nein',
      alsoSay: ['Falsch'],
      effect: CameraTexts.noEffect,
      result: Answer(false),
    ),
    CommandEntry(
      title: 'Tempolimit setzen',
      say: 'Tempolimit 50',
      alsoSay: ['Limit 50', 'Tempo 50', 'Tempolimit auf 50', 'Geschwindigkeit 50'],
      effect: 'Navi merkt sich 50 als Limit an dieser Stelle.',
      result: SetLimit(50),
    ),
    CommandEntry(
      title: LengthTexts.limitTitle,
      say: LengthTexts.limitSay,
      alsoSay: LengthTexts.limitAlso,
      effect: LengthTexts.limitEffect,
      result: Lasting(SetLimit(80), 2000),
    ),
    CommandEntry(
      title: LengthTexts.shortTitle,
      say: LengthTexts.shortSay,
      alsoSay: LengthTexts.shortAlso,
      effect: LengthTexts.limitEffect,
      result: Lasting(SetLimit(30), 50),
    ),
    CommandEntry(
      title: SignNames.exitTitle,
      say: SignNames.exitSay,
      alsoSay: SignNames.exitAlso,
      effect: SignNames.exitEffect,
      result: ExitLimit(60),
    ),
    CommandEntry(
      title: 'Limit mit Uhrzeit',
      say: 'Tempo 80 Uhrzeit 6 bis 22',
      alsoSay: ['80 von 6 bis 22 Uhr'],
      effect: 'Das Limit gilt nur in dieser Zeit, auch über Mitternacht (22 bis 6). Auf dem Schild steht „6–22 Uhr“. „Tempo“ kannst du weglassen, auch nach Schildern.',
      result: SetLimit(80, TimeWindow(360, 1320)),
    ),
    CommandEntry(
      title: 'Tempolimit beenden',
      say: 'Tempolimit Ende',
      alsoSay: ['Tempolimit aufgehoben', 'Tempolimit vorbei', 'Tempolimit frei'],
      effect:
          'Dein Limit verschwindet. Navi zeigt erst wieder eins, wenn du eins sagst oder die Karte ein neues kennt.',
      result: LiftLimit(),
    ),
    CommandEntry(
      title: 'Schild schon vorbei?',
      say: 'Tempo 80 minus 20 Meter',
      alsoSay: [],
      effect: 'Navi setzt das Schild 20 Meter früher. Das geht auch bei „Ortschaft“, „Ortschaft Ende“ und „Tempolimit Ende“. Ist das Schild schon gesetzt, reicht „minus 20“.',
      result: SetBack(SetLimit(80), 20),
    ),
    CommandEntry(
      title: TownTexts.startTitle,
      say: TownTexts.startSay,
      alsoSay: TownTexts.startAlso,
      effect: TownTexts.startEffect,
      result: StartTown(),
    ),
    CommandEntry(
      title: TownTexts.endTitle,
      say: TownTexts.endSay,
      alsoSay: TownTexts.endAlso,
      effect: TownTexts.endEffect,
      result: EndTown(),
    ),
    CommandEntry(
      title: TownTexts.removeTitle,
      say: TownTexts.removeSay,
      alsoSay: TownTexts.removeAlso,
      effect: TownTexts.removeEffect,
      result: RemoveTown(),
    ),
    CommandEntry(
      title: TownTexts.endRemoveTitle,
      say: TownTexts.endRemoveSay,
      alsoSay: TownTexts.endRemoveAlso,
      effect: TownTexts.endRemoveEffect,
      result: RemoveTown(end: true),
    ),
    CommandEntry(
      title: 'Baustelle melden',
      say: 'Baustelle 70',
      alsoSay: [],
      effect: 'Navi merkt sich eine Baustelle, mit Tempo 70. Ohne Zahl („Baustelle“) merkt es sich nur die Baustelle.',
      result: StartRoadworks(70),
    ),
    CommandEntry(
      title: 'Baustelle beenden',
      say: 'Baustelle Ende',
      alsoSay: ['Baustelle fertig', 'Baustelle vorbei', 'Baustelle aufgehoben', 'Baustelle beendet'],
      effect: 'Navi merkt sich: Die Baustelle ist hier zu Ende.',
      result: EndRoadworks(),
    ),
    CommandEntry(
      title: 'Baustelle weiter vorn',
      say: 'Baustelle 2 Kilometer voraus',
      alsoSay: ['Baustelle in 2 Kilometern'],
      effect: 'Navi trägt die Baustelle 2 Kilometer weiter vorn auf deiner Strecke ein, nicht am Auto.',
      result: RoadworksAhead(2000),
    ),
    CommandEntry(
      title: AheadVoiceTexts.pageTitle,
      say: AheadVoiceTexts.pageSay,
      alsoSay: AheadVoiceTexts.pageAlso,
      effect: AheadVoiceTexts.pageEffect,
      result: Advance(SetLimit(70), 300),
    ),
    CommandEntry(
      title: 'Baustelle löschen',
      say: 'Baustelle löschen',
      alsoSay: ['Baustelle weg', 'Baustelle entfernen', 'Baustelle ist nicht mehr da'],
      effect:
          'Navi löscht die alte gemerkte Baustelle, an der du gerade bist oder eben vorbeigefahren bist. '
          'Eben Gesagtes nimmst du mit „Zurück“ weg.',
      result: RoadworksGone(),
    ),
    CommandEntry(
      title: SignNames.limitRemoveTitle,
      say: SignNames.limitRemoveSay,
      alsoSay: SignNames.limitRemoveAlso,
      effect: SignNames.limitRemoveEffect,
      result: RemoveLimit(),
    ),
    CommandEntry(
      title: 'Limit hat sich geändert',
      say: 'Tempolimit 50 geändert',
      alsoSay: ['Tempolimit in 50 geändert'],
      effect: 'Der neue Wert ersetzt die alten gemerkten Werte an dieser Stelle.',
      result: SetLimit(50),
    ),
    CommandEntry(
      title: 'Sperre melden',
      say: 'Sperre',
      alsoSay: ['Straßensperre', 'Sperrung'],
      effect: 'Navi merkt sich: Die Straße ist hier gesperrt.',
      result: ReportClosure(),
    ),
    CommandEntry(
      title: 'Stau melden',
      say: 'Stau',
      alsoSay: [],
      effect: 'Navi merkt sich: Hier ist Stau.',
      result: ReportJam(),
    ),
    CommandEntry(
      title: TestCallTexts.cardTitle,
      say: TestCallTexts.cardSay,
      alsoSay: TestCallTexts.cardAlso,
      effect: TestCallTexts.cardEffect,
      result: TestCall(),
    ),
    ...gameCommandEntries,
  ];
}
