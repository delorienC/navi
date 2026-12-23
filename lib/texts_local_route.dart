/// Texts for the route the phone calculates itself (Diana). Spoken texts hold
/// no command word.
class LocalRouteTexts {
  static const banner = 'Route auf dem Handy berechnet';
  static const spoken = 'Route ohne Netz berechnet';
  static const detail = 'Ohne Verkehrslage';
  static const semantics = 'Route auf dem Handy berechnet. Ohne Netz, ohne aktuelle Verkehrslage.';
  static const reroutedSemantics = 'Neue Route steht. Auf dem Handy berechnet, ohne Verkehrslage.';
  static const legend = 'Kleines Handy im Hinweis: Navi hat die Route ohne Netz selbst berechnet, ohne Verkehrslage.';

  // Limits of the calculation on the phone (shown, not spoken)
  static const onlyHessen = 'Ohne Netz geht das nur in Hessen.';
  static const onlyCar = 'Ohne Netz geht das nur mit dem Auto.';
  static const failed = 'Ohne Netz keine Route gefunden. Navi versucht es weiter.';
}
