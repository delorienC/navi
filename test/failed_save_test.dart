import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/sign_game.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A storage that cannot write while [full].
class _FullStorage extends StorageService {
  bool full = true;

  @override
  Future<void> setTripInputs(List<String> entries) async {
    if (full) throw StateError('full');
    return super.setTripInputs(entries);
  }

  @override
  Future<void> setGame({
    required bool on,
    required List<String> signs,
    required List<String> counted,
    required String day,
    required int points,
  }) async {
    if (full) throw StateError('full');
    return super.setGame(on: on, signs: signs, counted: counted, day: day, points: points);
  }
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late _FullStorage storage;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    storage = _FullStorage();
  });

  test('inputs of the drive: a save that fails does not stop the next one', () async {
    final inputs = TripInputs(storage: storage);
    inputs.add(TripKind.sign, const LatLng(1, 1), 0);
    await _settle();
    storage.full = false;
    inputs.add(TripKind.sign, const LatLng(2, 2), 0);
    await _settle();
    expect(await StorageService().tripInputs(), hasLength(2));
    inputs.dispose();
  });

  test('game mode: a save that fails does not stop the next one', () async {
    final game = SignGame(storage: storage);
    await game.load();
    await game.setOn(true);
    await _settle();
    storage.full = false;
    await game.setOn(false);
    await game.setOn(true);
    await _settle();
    final again = SignGame(storage: StorageService());
    await again.load();
    expect(again.on, isTrue);
    game.dispose();
    again.dispose();
  });
}
