import 'dart:async';

import 'package:flutter/foundation.dart';

/// Where the test announcement stands.
enum TestCallState { idle, waiting, positive, negative }

/// The test announcement started with the button: Navi waits [wait] for the
/// word "Testansage"; heard is positive, else negative. The result stays until
/// a new test starts or [clear] is called.
class TestCallRun extends ChangeNotifier {
  static const wait = Duration(seconds: 8);

  TestCallState _state = TestCallState.idle;
  Timer? _timer;
  bool _disposed = false;

  TestCallState get state => _state;
  bool get waiting => _state == TestCallState.waiting;

  /// Starts waiting; [onTimeout] runs if nothing came in [wait].
  void begin(void Function() onTimeout) {
    _timer?.cancel();
    _timer = Timer(wait, onTimeout);
    _set(TestCallState.waiting);
  }

  /// The answer is known (also for a test said without the button).
  void finish({required bool positive}) {
    _timer?.cancel();
    _timer = null;
    _set(positive ? TestCallState.positive : TestCallState.negative);
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _set(TestCallState.idle);
  }

  void _set(TestCallState s) {
    _state = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
