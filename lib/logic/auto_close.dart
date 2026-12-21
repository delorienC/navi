import 'dart:async';

import 'package:flutter/foundation.dart';

/// An open/closed switch that closes by itself after [after], unless it is
/// closed earlier by hand. Used for the menu on the map.
class AutoClose extends ChangeNotifier implements ValueListenable<bool> {
  final Duration after;
  Timer? _timer;
  bool _open = false;

  AutoClose({this.after = const Duration(minutes: 5)});

  bool get open => _open;

  @override
  bool get value => _open;

  void toggle() => _open ? close() : openNow();

  void openNow() {
    _timer?.cancel();
    _timer = Timer(after, close);
    if (_open) return;
    _open = true;
    notifyListeners();
  }

  void close() {
    _timer?.cancel();
    _timer = null;
    if (!_open) return;
    _open = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
