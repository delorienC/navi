import 'dart:async';

import 'package:navi/logic/day_night.dart';
import 'package:navi/services/map_tiles.dart';

/// Runs before every test file: in widget tests no tile ever comes, and a
/// waiting one would count as a forgotten timer. map_tiles_test.dart sets it.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  CoarseTileProvider.patience = null;
  DayNight.clock = () => DateTime.utc(2026, 6, 21, 12); // always noon, whenever the tests run
  await testMain();
}
