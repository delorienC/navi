/// Texts of the page about the battery.
class BatteryTexts {
  static const title = 'Akkuverbrauch';
  static const wholePhone = 'Gemessen wird das ganze Handy, nicht nur Navi. Am Ladekabel wird nicht gemessen.';
  static const current = 'Laufende Fahrt';
  static const compare = 'Vergleich';
  static const last = 'Letzte Fahrten';

  /// A time as it is read aloud.
  static String minutesSpoken(int m) => m == 1 ? '1 Minute' : '$m Minuten';
  static String hoursSpoken(int h, int m) =>
      '${h == 1 ? '1 Stunde' : '$h Stunden'}${m == 0 ? '' : ' ${minutesSpoken(m)}'}';

  static String perHour(String percent) => '$percent % je Stunde';
  static String perHourSpoken(String name, String percent) => '$name: $percent Prozent je Stunde.';
  static String used(String percent, String time) => '$percent % in $time';
  static String drive(String percent, String time, String perHour) => '$percent % in $time · $perHour % je Stunde';
  static String driveSpoken(String percent, String time, String perHour) =>
      '$percent Prozent Akku in $time verbraucht, das sind $perHour Prozent je Stunde.';

  static String pluggedPart(String time) => '$time am Ladekabel, nicht gemessen';
  static String pluggedPartSpoken(String time) => '$time am Ladekabel wurden nicht gemessen.';
  static const pluggedWhole = 'Am Ladekabel, nicht gemessen';
  static const pluggedWholeSpoken = 'Die Fahrt war ganz am Ladekabel. Der Verbrauch wurde nicht gemessen.';
  static const tooLittle = 'Noch zu wenig gemessen';

  static const viewMap = 'Karte';
  static const viewHeadUp = 'Head-up-Anzeige';
  static const viewHidden = 'Hintergrund oder Bildschirm aus';
  static const micOn = 'Mikrofon an';
  static const micOff = 'Mikrofon aus';
  static const cameraOn = 'Schilder-Kamera an';
  static const cameraOff = 'Schilder-Kamera aus';

  static const empty =
      'Noch keine Fahrt gespeichert. Navi misst von selbst. '
      'Die letzten 20 Fahrten ab 5 Minuten bleiben nur auf diesem Handy, ohne Ort.';
  static const unknown = 'Dein Handy liefert keine Akkudaten. Der Verbrauch lässt sich nicht messen.';

  static const delete = 'Fahrten löschen';
  static const deleteTitle = 'Fahrten löschen?';
  static const deleteBody =
      'Alle gespeicherten Fahrten und ihre Akkuwerte werden von diesem Handy gelöscht. '
      'Das lässt sich nicht rückgängig machen.';
  static const deleteYes = 'Löschen';
}
