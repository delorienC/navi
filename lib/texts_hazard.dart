import 'logic/game/sign_kind.dart';
import 'texts_ahead.dart';
import 'texts_guidance.dart';

/// What the voice says before a remembered danger sign (Diana). A whole
/// sentence with a verb, so that it is no command for the microphone.
class HazardTexts {
  static const said = <SignKind, String>{
    SignKind.danger: 'liegt eine Gefahrstelle',
    SignKind.skid: 'droht Rutschgefahr',
    SignKind.slippery: 'droht Glätte',
    SignKind.rockfall: 'droht Steinschlag',
    SignKind.chippings: 'liegt Splitt',
    SignKind.plateChippings: 'liegt Rollsplitt',
    SignKind.unevenRoad: 'ist die Fahrbahn uneben',
    SignKind.narrow: 'wird die Fahrbahn eng',
    SignKind.narrowRight: 'wird es rechts eng',
    SignKind.narrowLeft: 'wird es links eng',
    SignKind.oncoming: 'kommt dir Verkehr entgegen',
    SignKind.jamDanger: 'droht ein Rückstau',
    SignKind.curve: 'wird es kurvig',
    SignKind.curveRight: 'kommt eine Rechtskurve',
    SignKind.curveLeft: 'kommt eine Linkskurve',
    SignKind.doubleCurveRight: 'kommt eine Doppelkurve, zuerst rechts',
    SignKind.doubleCurveLeft: 'kommt eine Doppelkurve, zuerst links',
  };

  /// [kinds] at one place, [m] metres ahead; the first two count.
  static String spoken(List<SignKind> kinds, int m) {
    final first = GuidanceTexts.inDistance(AheadTexts.metersSpoken(m), '${said[kinds.first]}');
    return kinds.length < 2 ? first : '$first. Danach ${said[kinds[1]]}.';
  }
}
