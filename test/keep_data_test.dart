import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android offers to keep the drivers entries when the app is removed', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final app = RegExp(r'<application[^>]*>').firstMatch(manifest)![0]!;
    expect(app, contains('android:hasFragileUserData="true"'));
    // The entries tell where the driver was: they stay out of cloud backups.
    expect(app, contains('android:allowBackup="false"'));
  });
}
