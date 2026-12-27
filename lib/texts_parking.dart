import 'services/format.dart';
import 'logic/parking_permit.dart';
import 'services/parking.dart';
import 'services/week_hours.dart';
import 'texts_guidance.dart';

/// Texts for the car parks at the destination.
class ParkingTexts {
  static const title = 'Parken am Ziel';
  static const car = 'Auto';
  static const motorbike = 'Motorrad';
  static const none = 'Keine Parkmöglichkeit in der Nähe gefunden';
  static const noWays = 'Parkwege konnten nicht berechnet werden';
  static const note =
      'Ob etwas frei ist, weiß Navi nicht. Schilder und Anwohnerparken gelten. '
      'Preise aus OpenStreetMap, vielleicht veraltet.';
  static const show = 'Parkmöglichkeiten anzeigen';
  static const hide = 'Parkmöglichkeiten ausblenden';
  static const look = 'Parkplatz suchen';
  static const lookNoMore = 'Parkplatzsuche beenden';
  static const lead = 'Dorthin';

  /// Following a grey way: in the banner, and said once.
  static const onWay = 'Weg zum Parken';
  static String onWayFrom(double? away) =>
      away == null ? onWay : '$onWay · ${distance(away).replaceFirst(' ', '\u00A0')}';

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
  static const permitTitle = 'Mein Parkausweis';
  static const permitNone = 'keiner';
  static const permitWhy =
      'Gib die Zone von deinem Ausweis ein. Navi zeigt diese Plätze dann wie normale. '
      'Es gilt das Schild vor Ort.';
  static const permitField = 'Zone';
  static const permitHint = 'Zone auf deinem Ausweis';
  static const permitSave = 'Speichern';
  static const permitRemove = 'Entfernen';
  static const myZone = 'Das ist meine Zone';
  static const freeSign = 'Kostenlos parken';
  static const permitSign = 'Nur mit Parkausweis';

  /// Said where the spaces beside the road begin.
  static String streetSpoken(Parking p, ParkingUse use) => switch (use) {
    ParkingUse.permit =>
      p.rule!.hours.known && !p.rule!.hours.always
          ? 'Ab hier brauchst du zeitweise einen Ausweis. Achte auf die Schilder.'
          : 'Ab hier brauchst du zum Parken einen Ausweis.',
    _ => reachedSpoken(ParkingKind.street),
  };

  /// Who may park there and when; nothing where all always may.
  static List<String> rule(Parking p, ParkingUse use) {
    final r = p.rule;
    if (r == null) return const [];
    if (use == ParkingUse.mine) return const ['Passt zu deinem Ausweis'];
    final zone = r.zone.isEmpty ? '' : ' Zone ${r.zone}', timed = r.hours.known && !r.hours.always;
    if (!r.permit) return ['${hours(r.hours)} Parkverbot'];
    return timed
        ? [hours(r.hours), 'mit Parkausweis$zone', 'sonst ohne Ausweis']
        : ['$permitSign$zone', 'Zeiten siehe Schild'];
  }

  static const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  /// "Mo–Fr 7–10, 16–22 Uhr, Sa 8–13 Uhr".
  static String hours(WeekHours h) {
    final byDays = <int, List<String>>{};
    for (final (days, from, to) in h.parts) {
      (byDays[days] ??= []).add('${_clock(from)}–${_clock(to)}');
    }
    return [
      for (final MapEntry(key: days, value: times) in byDays.entries)
        [
          if (days == 127) 'täglich' else _dayNames(days),
          if (times.first != '0–24') '${times.join(', ')} Uhr',
        ].join(' '),
    ].join(', ');
  }

  static String _clock(int quarters) =>
      quarters % 4 == 0 ? '${quarters ~/ 4}' : '${quarters ~/ 4}:${(quarters % 4 * 15).toString().padLeft(2, '0')}';

  static String _dayNames(int days) {
    final out = <String>[];
    for (var d = 0; d < 7; d++) {
      if (days & 1 << d == 0) continue;
      final first = d;
      while (d < 6 && days & 1 << (d + 1) != 0) {
        d++;
      }
      out.add(
        first == d
            ? _days[d]
            : d == first + 1
            ? '${_days[first]}, ${_days[d]}'
            : '${_days[first]}–${_days[d]}',
      );
    }
    return out.join(', ');
  }

  static const spoken = 'Ich führe dich jetzt zum Parkplatz.';

  static String kind(ParkingKind k) => switch (k) {
    ParkingKind.open => 'Parkplatz',
    ParkingKind.multiStorey => 'Parkhaus',
    ParkingKind.underground => 'Tiefgarage',
    ParkingKind.motorbike => 'Motorradparkplatz',
    ParkingKind.street => 'Am Straßenrand',
  };

  static String name(Parking p) => p.name.isEmpty || p.kind == ParkingKind.street ? kind(p.kind) : p.name;

  static String distance(double metres) => '${formatDistance(metres)} entfernt';

  /// Below the name: what kind it is, if the name does not say it; the street.
  /// [away]: how far it is to drive there; without a destination there is no walk.
  static String under(Parking p, double walk, {double? away}) => [
    if (p.kind == ParkingKind.street && p.name.isNotEmpty)
      p.name
    else if (p.name.isNotEmpty && !p.name.toLowerCase().contains(kind(p.kind).toLowerCase()))
      kind(p.kind),
    away == null ? '${formatDistance(walk)} zu Fuß' : distance(away),
  ].join(' · ');

  static String _money(int cents) => '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')} €';

  static String price(Parking p) {
    final paidAt = p.paidAt;
    final hour = p.hourCents, day = p.dayCents, stay = p.longest;
    return [
      if (hour == null && day == null)
        switch (p.fee) {
          ParkingFee.free => 'kostenlos',
          ParkingFee.paid when paidAt != null && paidAt.known =>
            '${ParkingPermit.instance.freeNow(p) ? 'jetzt kostenlos\n' : ''}kostenpflichtig ${hours(paidAt)}',
          ParkingFee.paid => 'kostenpflichtig',
          ParkingFee.unknown => 'Preis unbekannt',
        },
      if (hour != null) '${_money(hour)} je Stunde',
      if (day != null) '${_money(day)} je Tag',
      if (stay != null) 'höchstens ${_time(stay)}',
    ].join(' · ');
  }

  static String _time(Duration d) => d.inMinutes % 60 == 0
      ? GuidanceTexts.hours(d.inHours)
      : d.inMinutes < 60
      ? GuidanceTexts.minutes(d.inMinutes)
      : GuidanceTexts.hoursMinutes(d.inHours, d.inMinutes % 60);

  static String at(String goal) => goal.isEmpty ? '' : 'für $goal';

  static String sign(Parking p) => p.name.isEmpty ? kind(p.kind) : '${kind(p.kind)}, ${p.name}';

  static String semantics(int? number, Parking p, double walk, {double? away}) =>
      '${number == null ? '' : '$number: '}${name(p)}, ${under(p, walk, away: away).replaceAll(' ·', ',')}, ${price(p).replaceAll(' ·', ',').replaceAll('\n', ', ')}'
      '${[for (final r in rule(p, ParkingPermit.instance.use(p))) ', $r'].join()}';
}
