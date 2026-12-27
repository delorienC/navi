import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no file in lib/ has more than 400 lines', () {
    final long = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          if (f.readAsLinesSync().length > 400) '${f.path}: ${f.readAsLinesSync().length}',
    ];
    expect(long, isEmpty, reason: 'Move something with a job of its own into its own file');
  });
}
