import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/beep_guard.dart';
import 'package:navi/services/headset_mic.dart';
import 'package:navi/services/speech_listener.dart';
import 'package:speech_to_text/speech_to_text.dart';

class _NoBeep implements BeepMuter {
  @override
  Future<void> mute() async {}
  @override
  Future<void> unmute() async {}
}

class _Headset implements HeadsetMic {
  final calls = <String>[];
  @override
  final ValueNotifier<bool> used = ValueNotifier(false);
  @override
  Future<void> use() async => calls.add('use');
  @override
  Future<void> release() async => calls.add('release');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const speech = MethodChannel('plugin.csdcorp.com/speech_to_text');
  const channel = MethodChannel('navi/headset_mic');

  tearDown(() {
    messenger.setMockMethodCallHandler(speech, null);
    messenger.setMockMethodCallHandler(channel, null);
  });

  void tell(MethodChannel to, String method, Object what) => messenger.handlePlatformMessage(
    to.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, what)),
    (_) {},
  );

  test('the headset is held over all restarts and given back when the microphone goes off', () {
    var listens = 0;
    messenger.setMockMethodCallHandler(speech, (c) async {
      if (c.method == 'listen') listens++;
      return true;
    });
    fakeAsync((async) {
      final headset = _Headset();
      final listener = PlatformSpeechListener(
        muter: _NoBeep(),
        headset: headset,
        recogniser: SpeechToText.withMethodChannel(),
        now: () => DateTime(2026).add(async.elapsed),
      );
      listener.headsetAllowed = true;
      expect(headset.calls, isEmpty, reason: 'the microphone is off');
      listener.start(onSentence: (_, {alternates = const []}) {}, onHearing: (_) {}, onFailure: () {});
      async.elapse(const Duration(seconds: 1));
      for (var i = 0; i < 3; i++) {
        tell(speech, 'notifyStatus', 'listening');
        async.elapse(const Duration(seconds: 5));
        tell(speech, 'notifyStatus', 'notListening');
        tell(speech, 'notifyStatus', 'doneNoResult');
        async.elapse(const Duration(seconds: 2));
      }
      expect(listens, greaterThan(2));
      expect(headset.calls, ['use']);
      listener.stop();
      async.elapse(const Duration(seconds: 1));
      expect(headset.calls, ['use', 'release']);
    });
  });

  test('no permission: the headset stays free', () async {
    messenger.setMockMethodCallHandler(speech, (_) async => false);
    final headset = _Headset();
    final listener = PlatformSpeechListener(
      muter: _NoBeep(),
      headset: headset,
      recogniser: SpeechToText.withMethodChannel(),
    );
    final start = await listener.start(
      onSentence: (_, {alternates = const []}) {},
      onHearing: (_) {},
      onFailure: () {},
    );
    expect(start, ListenStart.denied);
    expect(headset.calls, isEmpty);
  });

  test('Android says which microphone is really used', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      return null;
    });
    final mic = PlatformHeadsetMic();
    debugDefaultTargetPlatformOverride = null;
    await mic.use();
    expect(mic.used.value, isFalse, reason: 'wanted is not yet used');
    tell(channel, 'used', true);
    await Future<void>.delayed(Duration.zero);
    expect(mic.used.value, isTrue);
    tell(channel, 'used', false);
    await Future<void>.delayed(Duration.zero);
    expect(mic.used.value, isFalse);
    await mic.release();
    expect(calls, ['use', 'release']);
  });

  test('the switch: off at first, and it works at once while the microphone is on', () {
    messenger.setMockMethodCallHandler(speech, (_) async => true);
    fakeAsync((async) {
      final headset = _Headset();
      final listener = PlatformSpeechListener(
        muter: _NoBeep(),
        headset: headset,
        recogniser: SpeechToText.withMethodChannel(),
        now: () => DateTime(2026).add(async.elapsed),
      );
      listener.start(onSentence: (_, {alternates = const []}) {}, onHearing: (_) {}, onFailure: () {});
      async.elapse(const Duration(seconds: 1));
      expect(headset.calls, isEmpty, reason: 'nobody allowed it');
      listener.headsetAllowed = true;
      expect(headset.calls, ['use']);
      listener.headsetAllowed = false;
      expect(headset.calls, ['use', 'release']);
      listener.stop();
      async.elapse(const Duration(seconds: 1));
      listener.headsetAllowed = true;
      expect(headset.calls, ['use', 'release', 'release'], reason: 'the microphone is off');
    });
  });

  test('only Android 12 and later can switch to a headset', () async {
    const device = MethodChannel('navi/device');
    addTearDown(() => messenger.setMockMethodCallHandler(device, null));
    var sdk = 30;
    messenger.setMockMethodCallHandler(device, (_) async => sdk);
    expect(await PlatformHeadsetMic.supported(), isFalse);
    sdk = 31;
    expect(await PlatformHeadsetMic.supported(), isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await PlatformHeadsetMic.supported(), isFalse);
    debugDefaultTargetPlatformOverride = null;
  });

  test('without the channel nothing breaks', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final mic = PlatformHeadsetMic();
    debugDefaultTargetPlatformOverride = null;
    await mic.use();
    await mic.release();
    expect(mic.used.value, isFalse);
  });
}
