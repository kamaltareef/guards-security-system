import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// הגדרות אבטחה של הפרויקט, שקל לשבור בלי לשים לב.

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('Android does not back up app data (queued photos) to the cloud', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:allowBackup="false"'));
    // בלי הרשאות שהאפליקציה לא צריכה, ובלי תעבורה לא מוצפנת.
    expect(manifest, isNot(contains('usesCleartextTraffic="true"')));
    for (final permission in const [
      'ACCESS_FINE_LOCATION',
      'ACCESS_COARSE_LOCATION',
      'READ_CONTACTS',
      'RECORD_AUDIO',
      'READ_EXTERNAL_STORAGE',
      'WRITE_EXTERNAL_STORAGE',
    ]) {
      expect(manifest, isNot(contains(permission)), reason: permission);
    }
  });

  test('Android may vibrate on a scan (FR-52.4); iOS needs nothing', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android.permission.VIBRATE'));
    // הצליל מושמע רק כשהאפליקציה פתוחה (FR-52.6).
    expect(
      _read('ios/Runner/Info.plist'),
      isNot(contains('UIBackgroundModes')),
    );
  });

  test('the torch needs no permission of its own (FR-53)', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, isNot(contains('android.permission.CAMERA')));
    expect(manifest, isNot(contains('FLASHLIGHT')));
    expect(manifest, isNot(contains('WAKE_LOCK')));
  });

  test('iOS explains why it needs the camera and the gallery', () {
    final plist = _read('ios/Runner/Info.plist');
    expect(plist, contains('NSCameraUsageDescription'));
    expect(plist, contains('NSPhotoLibraryUsageDescription'));
    expect(plist, isNot(contains('NSLocation')));
    expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
  });

  test('keys, the real aerial photo and the Web material stay out of Git', () {
    final ignored = _read('.gitignore').split(RegExp(r'\r?\n')).toSet();
    for (final line in const [
      'lib/firebase_options.dart',
      'android/app/google-services.json',
      'ios/Runner/GoogleService-Info.plist',
      'firebase.local.json',
      '.env*',
      'docs/spec/',
    ]) {
      expect(ignored, contains(line));
    }
    expect(File('assets/mock/site-aerial.jpg').existsSync(), isFalse);
    expect(File('tool/seed-map.mjs').existsSync(), isFalse);
  });

  test('firestore.rules denies everything that is not listed', () {
    final rules = _read('firestore.rules');
    expect(
      rules.replaceAll(RegExp(r'\s+'), ' '),
      contains('match /{document=**} { allow read, write: if false; }'),
    );
    // אין כלל פתוח לכולם.
    expect(rules, isNot(contains('if true')));
    expect(
      RegExp(r'allow[^;]*:\s*if\s+request\.auth\s*!=\s*null\s*;')
          .hasMatch(rules),
      isFalse,
    );
    // כל אוסף נתונים דורש משתמש פעיל.
    for (final collection in const [
      'maps',
      'mapImages',
      'areas',
      'layers',
      'points',
      'reports',
      'reportPhotos',
      'checklist',
      'checks',
    ]) {
      final block = RegExp(
        'match /$collection/\\{id\\} \\{(.*?)\\n    \\}',
        dotAll: true,
      ).firstMatch(rules.replaceAll('\r\n', '\n'));
      expect(block, isNotNull, reason: collection);
      expect(block!.group(1), contains('allow read: if canUseApp();'));
    }
    // גרסאות של דיווח (FR-48): נכתבות פעם אחת, בלי עדכון ומחיקה.
    final versions = RegExp(
      r'match /versions/\{n\} \{(.*?)\n      \}',
      dotAll: true,
    ).firstMatch(rules.replaceAll('\r\n', '\n'));
    expect(versions, isNotNull);
    expect(versions!.group(1), contains('allow read: if canUseApp();'));
    expect(versions.group(1), contains('allow create: if canUseApp() &&'));
    expect(versions.group(1), isNot(matches(RegExp('update|delete|write'))));
  });

  test('only the mock map is bundled as an asset', () {
    final pubspec = _read('pubspec.yaml');
    expect(pubspec, contains('- assets/mock/site-mock.jpg'));
    expect(
      Directory('assets/mock').listSync().map((f) => f.uri.pathSegments.last),
      ['site-mock.jpg'],
    );
  });
}
