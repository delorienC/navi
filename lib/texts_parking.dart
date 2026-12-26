import 'services/format.dart';
import 'services/parking.dart';

/// Texts for the car parks at the destination (Diana).
class ParkingTexts {
  static const button = 'Parken';
  static const title = 'Parken am Ziel';
  static const car = 'Auto';
  static const motorbike = 'Motorrad';
  static const none = 'Keinen Parkplatz in der Nähe gefunden';
  static const note = 'Preise aus OpenStreetMap, vielleicht veraltet. Es gilt das Schild vor Ort.';
  static const spoken = 'Ich führe dich jetzt zum Parkplatz.';

  static String kind(ParkingKind k) => switch (k) {
        ParkingKind.open => 'Parkplatz',
        ParkingKind.multiStorey => 'Parkhaus',
        ParkingKind.underground => 'Tiefgarage',
        ParkingKind.motorbike => 'Motorradparkplatz',
      };

  static String name(Parking p) => p.name.isEmpty ? kind(p.kind) : p.name;

  /// Below the name: what kind it is, if the name does not say it.
  static String under(Parking p, double walk) => [
        if (p.name.isNotEmpty && !p.name.toLowerCase().contains(kind(p.kind).toLowerCase())) kind(p.kind),
        '${formatDistance(walk)} zu Fuß',
      ].join(' · ');

  static String _money(int cents) => '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')} €';

  static String price(Parking p) {
    final hour = p.hourCents, day = p.dayCents, stay = p.longest;
    return [
      if (hour == null && day == null)
        switch (p.fee) {
          ParkingFee.free => 'kostenlos',
          ParkingFee.paid => 'kostenpflichtig',
          ParkingFee.unknown => 'Preis unbekannt',
        },
      if (hour != null) '${_money(hour)} je Stunde',
      if (day != null) '${_money(day)} je Tag',
      if (stay != null) 'höchstens ${_time(stay)}',
    ].join(' · ');
  }

  static String _time(Duration d) => d.inMinutes % 60 == 0
      ? '${d.inHours} Std.'
      : d.inMinutes < 60
          ? '${d.inMinutes} Min.'
          : '${d.inHours} Std. ${d.inMinutes % 60} Min.';

  static String at(String goal) => goal.isEmpty ? '' : 'für $goal';

  static String semantics(int number, Parking p, double walk) =>
      '$number: ${name(p)}, ${under(p, walk).replaceAll(' ·', ',')}, ${price(p).replaceAll(' ·', ',')}';
}
