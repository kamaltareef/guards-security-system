import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'site_seed.dart';

/// `flutter test tool/export_seed.dart`, אחרי כל שינוי ב-`mock_map_data.dart`.
void main() {
  test('export the site data for firebase/seed', () {
    File(seedPath).writeAsStringSync(siteSeedJson());
  });
}
