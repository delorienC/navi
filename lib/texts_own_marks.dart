/// Texts of the own speed limits on the map (Diana, specs/diana-voraus.md).
class OwnMarkTexts {
  static String semantics(int kmh) => 'Dein Limit $kmh. Von dir eingetragen.';
  static const liftedSemantics = 'Dein Limit aufgehoben. Von dir eingetragen.';
  static const legend = 'Zahl im Schild mit blauem Rand: dein eigenes Limit, von dir eingetragen.';
}
