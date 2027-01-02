import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/sign_extra.dart';
import 'package:navi/logic/sign_reading.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/training_folder.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/north_drive.dart';

final _cut = Uint8List(SignPictures.width * SignPictures.height * 4);
final _jpeg = Uint8List.fromList([1, 2, 3]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const device = MethodChannel('navi/device');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  late DateTime now;
  void phone(int sdk) => messenger.setMockMethodCallHandler(device, (_) async => sdk);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('training');
    now = DateTime(2026, 5, 4);
    SharedPreferences.setMockInitialValues({});
    phone(30);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(device, null);
    debugDefaultTargetPlatformOverride = null;
    tmp.deleteSync(recursive: true);
  });

  final folder = TrainingFolder.name;
  Set<String> files() {
    final dir = Directory('${tmp.path}/$folder');
    return !dir.existsSync() ? {} : {for (final f in dir.listSync()) f.uri.pathSegments.last};
  }

  Future<TripInputs> inputs() async {
    final i = TripInputs(
      storage: StorageService(),
      pictures: SignPictures(support: () async => tmp),
      training: TrainingFolder(shared: () async => tmp),
      now: () => now,
    );
    await i.loaded;
    return i;
  }

  void add(TripInputs i) => i.add(
    TripKind.asked,
    NorthDrive.at(0),
    0,
    sign: 70,
    picture: (
      cut: _cut,
      photo: Future.value(_jpeg),
      box: (x: .5, y: .25, r: .02),
      reading: const SignReading((kmh: 70, sign: null), plate: (kind: PlateKind.length, value: 2000)),
    ),
  );

  /// Waits until all that was begun is done.
  Future<void> done(TripInputs i) => i.training.sync(i.entries).then((_) => i.training.use(true, i.entries));

  test('off at first: nothing is laid out', () async {
    final i = await inputs();
    add(i);
    i.put(i.entries.single.copyWith(checked: true));
    await i.training.sync(i.entries);
    expect(files(), isEmpty);
  });

  test('on: the photos that are answered, without place, time and date', () async {
    final i = await inputs();
    await i.train(true);
    add(i);
    await done(i);
    expect(files(), isEmpty, reason: 'not answered yet');
    i.put(i.entries.single.copyWith(checked: true, extra: const SignExtra(length: 500)));
    await done(i);
    final name = i.entries.single.photo!;
    expect(files(), {'$name.jpg', '$name.png', '$name.json'});
    final json = File('${tmp.path}/$folder/$name.json');
    expect(jsonDecode(json.readAsStringSync()), {
      'read': {
        'kmh': 70,
        'plate': ['length', 2000],
      },
      'extra': {'length': 500},
      'elsewhere': true,
      'box': [.5, .25, .02],
    });
    for (final f in Directory('${tmp.path}/$folder').listSync()) {
      expect(f.statSync().modified.toUtc().year, 2000);
    }
    expect(File('${tmp.path}/$folder/$name.jpg').readAsBytesSync(), _jpeg);

    // Another answer is written anew.
    i.put(i.entries.single.become(const TripWhat.limit(60), extra: const SignExtra()));
    await done(i);
    expect(jsonDecode(json.readAsStringSync()), containsPair('answer', {'kind': 'limit', 'limit': 60}));
  });

  for (final (how, act) in <(String, Future<void> Function(TripInputs i))>[
    ('the switch goes off', (i) => i.train(false)),
    (
      'the entry is deleted',
      (i) async {
        i.drop(i.entries.single.id);
        await done(i);
      },
    ),
    (
      'a week has passed',
      (i) async {
        now = now.add(const Duration(days: 7));
        i.dropOld();
        await done(i);
      },
    ),
  ]) {
    test('all is deleted when $how', () async {
      final i = await inputs();
      await i.train(true);
      add(i);
      i.put(i.entries.single.copyWith(checked: true));
      await done(i);
      expect(files(), hasLength(3));
      await act(i);
      expect(Directory('${tmp.path}/$folder').existsSync(), isFalse);
    });
  }

  test('what was left behind goes at the next start with the switch off', () async {
    File('${tmp.path}/$folder/x.jpg').createSync(recursive: true);
    final i = await inputs();
    await i.train(false);
    expect(files(), isEmpty);
  });

  test('not where other apps could read it, and not on the iPhone', () async {
    Future<void> tryIt() async {
      expect(await TrainingFolder.possible(), isFalse);
      final i = await inputs();
      await i.train(true);
      add(i);
      i.put(i.entries.single.copyWith(checked: true));
      await done(i);
      expect(files(), isEmpty);
    }

    phone(29);
    await tryIt();
    phone(35);
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tryIt();
  });
}
