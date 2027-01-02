import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/training_folder.dart';

void main() {
  test('Android offers to keep the drivers entries when the app is removed', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final app = RegExp(r'<application[^>]*>').firstMatch(manifest)![0]!;
    expect(app, contains('android:hasFragileUserData="true"'));
    // The entries tell where the driver was: they stay out of cloud backups.
    expect(app, contains('android:allowBackup="false"'));
  });

  test('Android 12 and later keep the entries out of the cloud, not off a new phone', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml').readAsStringSync();
    final cloud = RegExp(r'<cloud-backup>(.*?)</cloud-backup>', dotAll: true).firstMatch(rules)![1]!;
    for (final domain in ['root', 'file', 'database', 'sharedpref', 'external']) {
      expect(cloud, contains('<exclude domain="$domain" path="." />'));
      if (domain != 'external') expect(cloud, contains('<exclude domain="device_$domain" path="." />'));
    }
    // All goes to a new phone but the pictures of signs: what is not left out is in.
    final move = RegExp(r'<device-transfer>(.*?)</device-transfer>', dotAll: true).firstMatch(rules)![1]!;
    expect(move.trim().split(RegExp(r'\n\s*')), [
      '<exclude domain="file" path="${SignPictures.folder}/" />',
      '<exclude domain="external" path="${TrainingFolder.name}/" />',
    ]);
  });

  test('the Gradle that builds the app is checked before it is run', () {
    final wrapper = File('android/gradle/wrapper/gradle-wrapper.properties').readAsStringSync();
    expect(wrapper, contains('gradle-9.5.0-all.zip'));
    expect(wrapper, contains('distributionSha256Sum=a3c4ba4aca8f0075688b9c5b18939fd28e8cb4357c227da5c1d9f38343791439'));
  });
}
