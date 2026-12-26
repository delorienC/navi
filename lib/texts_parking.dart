import 'services/format.dart';
import 'services/parking.dart';

/// Texts for the car parks at the destination (Diana).
class ParkingTexts {
  static const title = 'Parken am Ziel';
  static const car = 'Auto';
  static const motorbike = 'Motorrad';
  static const none = 'Keine Parkmöglichkeit in der Nähe gefunden';
  static const noWays = 'Parkwege konnten nicht berechnet werden';
  static const note = 'Ob etwas frei ist, weiß Navi nicht. Schilder und Anwohnerparken gelten. '
      'Preise aus OpenStreetMap, vielleicht veraltet.';
  static const show = 'Parkmöglichkeiten anzeigen';
  static const hide = 'Parkmöglichkeiten ausblenden';
  static const lead = 'Dorthin';

  /// Following a grey way: in the banner, and said once.
  static const onWay = 'Weg zum Parken';
  /// In the banner once no turn is left before the place.
  static String ahead(ParkingKind k) => kind(k);

  static const onWaySpoken = 'Ich zeige dir den Weg zum Parken.';

  static String reached(ParkingKind k) => switch (k) {
        ParkingKind.street => 'Parken am Straßenrand',
        ParkingKind.open || ParkingKind.motorbike => 'Parkplatz erreicht',
        ParkingKind.multiStorey => 'Parkhaus erreicht',
        ParkingKind.underground => 'Tiefgarage erreicht',
      };

  static String reachedSpoken(ParkingKind k) => switch (k) {
        ParkingKind.street => 'Ab hier kannst du am Straßenrand parken.',
        ParkingKind.open || ParkingKind.motorbike => 'Hier ist der Parkplatz.',
        ParkingKind.multiStorey => 'Hier ist das Parkhaus.',
        ParkingKind.underground => 'Hier ist die Tiefgarage.',
      };
  static const spoken = 'Ich führe dich jetzt zum Parkplatz.';

  static String kind(ParkingKind k) => switch (k) {
        ParkingKind.open => 'Parkplatz',
        ParkingKind.multiStorey => 'Parkhaus',
        ParkingKind.underground => 'Tiefgarage',
        ParkingKind.motorbike => 'Motorradparkplatz',
        ParkingKind.street => 'Am Straßenrand',
      };

  static String name(Parking p) => p.name.isEmpty || p.kind == ParkingKind.street ? kind(p.kind) : p.name;

  /// Below the name: what kind it is, if the name does not say it; the street.
  static String under(Parking p, double walk) => [
        if (p.kind == ParkingKind.street && p.name.isNotEmpty) p.name
        else if (p.name.isNotEmpty && !p.name.toLowerCase().contains(kind(p.kind).toLowerCase())) kind(p.kind),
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

  static String sign(Parking p) => p.name.isEmpty ? kind(p.kind) : '${kind(p.kind)}, ${p.name}';

  static String semantics(int? number, Parking p, double walk) =>
      '${number == null ? '' : '$number: '}${name(p)}, ${under(p, walk).replaceAll(' ·', ',')}, ${price(p).replaceAll(' ·', ',')}';
}
