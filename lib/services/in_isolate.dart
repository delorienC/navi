import 'dart:async';
import 'dart:isolate';

import 'error_trace.dart';

/// A calculation that hands over its results one by one.
typedef Work<T> = void Function(void Function(T) give);

/// Runs what [prepare] returns in an isolate of its own and passes on what it
/// gives. The isolate ends at once when nobody listens any more: on a phone
/// an old calculation would slow down the new one. Errors end the stream and are
/// noted as [name] (see [ErrorTrace]).
Stream<T> inIsolate<T>(Future<Work<T>?> Function() prepare, {String name = 'calculation in the background'}) {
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
      port.listen((m) {
        if (m is _Given<T>) return out.add(m.value);
        if (m is _Noted) return ErrorTrace.takeIn(m.notes);
        end();
      });
      try {
        final work = await prepare();
        if (over) return;
        if (work == null) return end();
        final started = await Isolate.spawn(
          _run<T>,
          (port.sendPort, work, name),
          onExit: port.sendPort,
          onError: port.sendPort,
        );
        over ? started.kill(priority: Isolate.immediate) : isolate = started;
      } catch (e) {
        ErrorTrace.note(name, e);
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

class _Noted {
  final List<(String, String)> notes;
  const _Noted(this.notes);
}

Future<void> _run<T>((SendPort, Work<T>, String) job) async {
  final (port, work, name) = job;
  final (_, notes) = await ErrorTrace.carry(() {
    try {
      work((v) => port.send(_Given<T>(v)));
    } catch (e) {
      ErrorTrace.note(name, e);
    }
  });
  port.send(_Noted(notes));
}
