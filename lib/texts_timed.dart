import 'logic/time_window.dart';

/// Texts for a limit with hours ("Tempo 80, Uhrzeit 6 bis 22"), by Diana.
/// No announcement begins or ends with a command word, so the microphone
/// never takes them for a command.
class TimedTexts {
  static const name = 'Uhrzeit';
  static String withUhr(String time) => '$time Uhr';
  static String hourAndMinute(int hour, int minute) => '$hour Uhr $minute';
  static String _to(int m) => m % 60 == 0 ? withUhr(TimeWindow.spoken(m)) : TimeWindow.spoken(m);

  static String _range(TimeWindow w) => '${TimeWindow.spoken(w.from)} bis ${_to(w.to)}';

  static String banner(int kmh, TimeWindow w) => 'Verstanden: $kmh, ${w.label} Uhr';
  static String nowOffBanner(int kmh, TimeWindow w) => '$kmh gespeichert, ${w.label} Uhr. Gilt gerade nicht.';
  static String semantics(int kmh, TimeWindow w) => 'Limit $kmh, gilt von ${_range(w)}.';
  static String signSemantics(TimeWindow w) => 'Zusatzschild, ${_range(w)}';
  static String nowOn(int kmh) => 'Tempo $kmh gilt jetzt';
  static String nowOff(int kmh) => 'Tempo $kmh gilt nicht mehr';
  static String until(TimeWindow w, DateTime now) => 'bis ${TimeWindow.hm(w.nextSwitch(now))} Uhr';
  static const notHeardBanner = 'Uhrzeit nicht verstanden';
}
