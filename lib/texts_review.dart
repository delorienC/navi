import 'texts_length.dart';
import 'texts_timed.dart';

/// The words of the page "Schilder prüfen". Nothing here is spoken.
class ReviewTexts {
  static const title = 'Schilder prüfen';
  static const recent = 'Schilder der letzten 7 Tage';
  static String menuLine(int open) => '$open noch ungeprüft';

  // Mini window after the drive
  static String finished(int n) => n == 1 ? 'Fahrt beendet. 1 Eintrag prüfen.' : 'Fahrt beendet. $n Einträge prüfen.';
  static const check = 'Prüfen';
  static const later = 'Später';
  static const keptHint = 'Prüfen bleibt gespeichert. Im Stand tippst du auf den runden Knopf „Schilder prüfen“.';
  static const standOnly = 'Prüfen geht nur im Stand.';

  // The questions
  static const questions = 'Fragen zur Fahrt';
  static const intro = 'Tippe bei jeder Frage auf eine Antwort.';
  static const allAnswered = 'Alle Fragen beantwortet';
  static const done = 'Fertig';
  static const answered = 'Beantwortet, letzte 7 Tage';
  static const answeredNote = 'Nach 7 Tagen löscht Navi die Fotos.';

  // Where, when and which way
  static String time(String time, {String? date}) => date == null ? '$time Uhr' : '$date $time Uhr';
  // The two words stay in one line.
  static const towards = [
    'Richtung\u00A0Norden',
    'Richtung\u00A0Nordosten',
    'Richtung\u00A0Osten',
    'Richtung\u00A0Südosten',
    'Richtung\u00A0Süden',
    'Richtung\u00A0Südwesten',
    'Richtung\u00A0Westen',
    'Richtung\u00A0Nordwesten',
  ];
  static const towardsUnknown = 'Richtung\u00A0unbekannt';
  static String mapSemantics(String towards, String time, String? street) =>
      'Karte: Hier bist du $towards gefahren. ${street == null ? '' : '$street, '}$time.';
  static String mapPlaceSemantics(String time, String? street) =>
      'Karte: ${street == null ? '' : '$street, '}$time. $towardsUnknown.';

  static const wayNote = 'Blaue Linie: so bist du gefahren. Die Pfeilspitzen zeigen die Richtung.';

  // Entry
  static String heard(String h) => 'Gehört: „$h“';
  static const tapped = 'Eingetragen mit Fingertipp';
  static const automatic = 'Automatisch eingetragen';
  static const checked = 'Geprüft';
  static const deleted = 'Gelöscht';
  static const unchecked = 'Noch nicht geprüft';
  static const undo = 'Rückgängig';
  static const right = 'Stimmt';
  static const delete = 'Löschen';
  static const move = 'Verschieben';
  static const wrong = 'Falsch verstanden';
  static const pickSign = 'Schild wählen';
  static const rightSemantics = 'Stimmt. Der Eintrag bleibt.';
  static const deleteSemantics = 'Eintrag löschen.';
  static const moveSemantics = 'Eintrag auf der Karte verschieben.';
  static const wrongSemantics = 'Falsch verstanden. Du wählst das richtige Schild oder die richtige Zahl.';
  static String allRight(int n) => 'Alle stimmen ($n)';
  static String entrySemantics(String name, bool isChecked) => '$name. ${isChecked ? '$checked.' : '$unchecked.'}';

  static String deletedSemantics(String name) => '$name. $deleted.';

  // Roadworks not confirmed for four weeks
  static const staleHeader = 'Länger nicht bestätigt';
  static const staleQuestion = 'Baustelle noch da?';
  static const staleRight = 'Noch da';
  static const staleRightSemantics = 'Baustelle ist noch da';
  static const staleDeleteSemantics = 'Baustelle ist weg. Eintrag löschen.';
  static String lastSeen(int weeks) => 'Zuletzt bestätigt vor $weeks ${weeks == 1 ? 'Woche' : 'Wochen'}';
  static String staleSemantics(int weeks) =>
      'Baustelle, zuletzt bestätigt vor $weeks ${weeks == 1 ? 'Woche' : 'Wochen'}. Noch da?';

  // A sign that may only have been for those who turn off
  static String askedQuestion(int kmh) => 'Galt Tempo $kmh für dich?';
  static const yes = 'Ja';
  static String yesSemantics(int kmh) => 'Ja. Tempo $kmh wird an dieser Stelle gespeichert.';
  static const no = 'Nein';
  static const noSemantics = 'Nein. Es wird nichts gespeichert.';

  // Roadworks the camera did not see any more
  static const goneQuestion = 'Baustelle gelöscht. Ist sie wirklich weg?';
  static const gone = 'Ist weg';
  static const goneSemantics = 'Ist weg. Die Baustelle bleibt gelöscht.';
  static const stillThereSemantics = 'Noch da. Die Baustelle wird wiederhergestellt.';

  // Move
  static const moveHint = 'Zieh das Schild an die richtige Stelle oder verschiebe die Karte.';
  static const moveHandle = 'Schild zum Verschieben';
  static const here = 'Hier';
  static const cancel = 'Abbrechen';
  static const back10 = '10 m zurück';
  static const forward10 = '10 m vor';

  // Choose again
  static const chooseTitle = 'Was war es?';

  // Names
  static String limit(int sign) => sign == 0 ? LengthTexts.limitEnd : 'Tempo $sign';
  static const town = 'Ortschaft';
  static const townEnd = 'Ortschaft Ende';
  static const works = 'Baustelle';
  static const worksNoted = 'Baustelle (vorgemerkt)';
  static const unclear = 'Unklar gehört';
}

/// "Ergänzen": what else stands below a sign.
class ExtraTexts {
  static const button = 'Ergänzen';
  static const buttonSemantics = 'Eintrag ergänzen. Was noch unter dem Schild stand.';
  static const title = 'Was stand noch darunter?';
  static const take = 'Übernehmen';

  static const second = 'Zweites Schild';
  static const noSecond = 'Zweites Schild entfernen';
  static const hours = TimedTexts.name;
  static const from = 'von';
  static const to = 'bis';
  static const noHours = 'Uhrzeit entfernen';
  static const length = 'Gilt für …';
  static const lengthSemantics = 'Länge: gilt für eine Strecke, zum Beispiel 2 Kilometer';
  static const begins = 'Beginnt in …';
  static const beginsSemantics = 'Beginnt erst später, zum Beispiel in 200 Metern';
  static const left = 'Pfeil links';
  static const leftSemantics = 'Zusatz: Pfeil nach links';
  static const right = 'Pfeil rechts';
  static const rightSemantics = 'Zusatz: Pfeil nach rechts';
  static const wet = 'Bei Nässe';
  static const lorries = 'Nur Lkw';
  static const lorriesSemantics = 'Nur für Lastwagen';

  // What was added, in one line at the entry
  static String lasts(String length) => 'Gilt für $length';
  static String beginsIn(String distance) => 'Beginnt in $distance';
  static String below(String name) => '$second: $name';

  static const unread = 'Zusatz nicht gelesen';
  static const unreadSemantics = 'Unter dem Schild steht ein Zusatz, den die Kamera nicht gelesen hat.';
}
