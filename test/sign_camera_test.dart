import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_camera.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('navi/camera');

  final calls = <String>[];
  final asked = <Object?>[];
  void answer(Object? Function() value) => messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    if (call.method == 'start') asked.add(call.arguments);
    return value();
  });

  SignCamera camera([TargetPlatform platform = TargetPlatform.android]) {
    debugDefaultTargetPlatformOverride = platform;
    final made = PlatformSignCamera();
    debugDefaultTargetPlatformOverride = null;
    return made;
  }

  /// A picture of 4x2 pixels, u and v interleaved as most phones give them.
  Map<String, Object?> picture([Map<String, Object?> change = const {}]) => {
    'y': Uint8List(8),
    'u': Uint8List(3),
    'v': Uint8List(3),
    'width': 4,
    'height': 2,
    'yStride': 4,
    'uvStride': 4,
    'uvPixelStride': 2,
    'rotation': 90,
    ...change,
  };

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('the answers of start', () async {
    final answers = {true: CameraStart.on, 'denied': CameraStart.denied, 'failed': CameraStart.failed};
    for (final MapEntry(:key, :value) in answers.entries) {
      answer(() => key);
      expect(await camera().start(), value);
    }
    answer(() => null);
    expect(await camera().start(), CameraStart.failed);
    answer(() => throw PlatformException(code: 'x'));
    expect(await camera().start(), CameraStart.failed);
  });

  test('the phone may only ask for the permission when told so', () async {
    asked.clear();
    answer(() => true);
    await camera().start();
    await camera().start(ask: true);
    expect(asked, [
      {'ask': false, 'focus': null},
      {'ask': true, 'focus': null},
    ]);
  });

  test('the kept distance goes along with the start', () async {
    asked.clear();
    answer(() => true);
    await camera().start(focus: .25);
    expect(asked, [
      {'ask': false, 'focus': .25},
    ]);
  });

  test('the place to focus on is passed on, and what came of it', () async {
    final places = <Object?>[];
    Object? distance = .25;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'focus');
      places.add(call.arguments);
      return distance;
    });
    final c = camera();
    expect(await c.focusAt(.3, .6), .25);
    distance = null;
    expect(await c.focusAt(.5, .5), isNull);
    await c.focusBySelf();
    expect(places, [
      {'x': .3, 'y': .6},
      {'x': .5, 'y': .5},
      <String, Object?>{},
    ]);
  });

  test('making the camera asks for nothing', () {
    answer(() => true);
    expect(camera().available, isTrue);
    expect(calls, isEmpty);
  });

  test('a picture with all its values', () async {
    answer(picture);
    final frame = (await camera().frame())!;
    expect([frame.width, frame.height, frame.yStride, frame.uvStride], [4, 2, 4, 4]);
    expect([frame.uvPixelStride, frame.rotation], [2, 90]);
    expect([frame.y.length, frame.u.length, frame.v.length], [8, 3, 3]);
  });

  test('no picture and broken pictures give null', () async {
    final broken = <Map<String, Object?>?>[
      null,
      picture({'y': Uint8List(7)}),
      picture({'u': Uint8List(2)}),
      picture({'v': null}),
      picture({'width': 0}),
      picture({'height': '2'}),
      picture({'yStride': 3}),
      picture({'uvStride': 2}),
      picture({'uvPixelStride': 0}),
      picture({'rotation': 45}),
    ];
    for (final one in broken) {
      answer(() => one);
      expect(await camera().frame(), isNull, reason: '$one');
    }
    answer(() => 'nonsense');
    expect(await camera().frame(), isNull);
  });

  test('without the channel nothing breaks', () async {
    final c = camera();
    expect(await c.start(), CameraStart.failed);
    expect(await c.frame(), isNull);
    expect(await c.focusAt(.5, .5), isNull);
    await c.focusBySelf();
    await c.stop();
  });

  test('the iPhone has no camera yet and the channel is not asked', () async {
    answer(() => true);
    final c = camera(TargetPlatform.iOS);
    expect(c.available, isFalse);
    expect(await c.start(), CameraStart.failed);
    expect(await c.frame(), isNull);
    await c.stop();
    expect(calls, isEmpty);
  });

  test('stop is passed on', () async {
    answer(() => null);
    await camera().stop();
    expect(calls, ['stop']);
  });
}
