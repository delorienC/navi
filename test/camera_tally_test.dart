import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_tally.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_view.dart';

import 'support/sign_looks.dart';

void main() {
  test('the work in the dark is told apart from that by day, only in numbers', () {
    final t = CameraTally();
    SignView view(double light, int places, int ms, double grain) => SignView(
      [for (var i = 0; i < places; i++) other(), shape(SeenSign.stop)],
      width: 320,
      height: 180,
      light: light,
      ms: ms,
      grain: grain,
      iso: 800,
    );
    t
      ..add(view(110, 4, 60, .5), all: true)
      ..add(view(20, 24, 200, 6), all: false)
      ..add(view(10, 22, 700, 8), all: true);
    final m = t.toJson();
    expect(m['in_day'], containsPair('limit_places', 4));
    expect(m['in_dusk'], isNull);
    expect(m['in_dark'], {
      'pictures': 2,
      'limit_places': 23.0,
      'other_places': 1.0,
      'ms': 200.0,
      'ms_all': 700.0,
      'grain': 7.0,
      'iso': 800.0,
    });
  });
}
