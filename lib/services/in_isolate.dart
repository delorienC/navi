import 'dart:async';
import 'dart:isolate';

/// A calculation that hands over its results one by one.
typedef Work<T> = void Function(void Function(T) give);

/// Runs what [prepare] returns in an isolate of its own and passes on what it
/// gives. The isolate ends at once when nobody listens any more: on a phone
/// an old calculation would slow down the new one. Errors end the stream.
Stream<T> inIsolate<T>(Future<Work<T>?> Function() prepare) {
  Isolate? isolate;
  final port = ReceivePort();
  late final StreamController<T> out;
  var over = false;
  void end() {
    if (over) return;
    over = true;
    isolate?.kill(priority: Isolate.immediate);
    port.close();
    out.close();
  }

  out = StreamController<T>(
    onListen: () async {
      port.listen((m) => m is _Given<T> ? out.add(m.value) : end());
      try {
        final work = await prepare();
        if (over) return;
        if (work == null) return end();
        final started = await Isolate.spawn(_run<T>, (port.sendPort, work), onExit: port.sendPort, onError: port.sendPort);
        over ? started.kill(priority: Isolate.immediate) : isolate = started;
      } catch (_) {
        end();
      }
    },
    onCancel: end,
  );
  return out.stream;
}

class _Given<T> {
  final T value;
  const _Given(this.value);
}

void _run<T>((SendPort, Work<T>) job) => job.$2((v) => job.$1.send(_Given<T>(v)));
