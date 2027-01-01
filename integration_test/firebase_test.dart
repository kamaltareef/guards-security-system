import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/backend.dart';
import 'package:guards_security_system/data/firebase/firebase_auth_repository.dart';
import 'package:guards_security_system/data/firebase/firebase_setup_repository.dart';
import 'package:guards_security_system/data/firebase/firebase_start.dart';
import 'package:guards_security_system/data/firebase/firestore_checklist_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_checkpoint_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_map_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_patrol_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_reports_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_users_repository.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:integration_test/integration_test.dart';

import '../test/contract/accounts_contract.dart';
import '../test/contract/patrols_contract.dart';
import '../test/contract/reports_contract.dart';
import '../test/contract/setup_contract.dart';
import '../test/contract/site_contract.dart';

/// קוד הקמה חדש, כמו מנהל המערכת בקונסול. ההרשאה `owner` קיימת רק באמולטור.
Future<void> _issueCode(String code) async {
  final client = HttpClient();
  final url = Uri.parse(
    'http://127.0.0.1:8080/v1/projects/demo-nightguard/databases/(default)'
    '/documents/setup/officer',
  );
  final request = await client.patchUrl(url);
  request.headers
    ..set('Authorization', 'Bearer owner')
    ..contentType = ContentType.json;
  request.write(
    jsonEncode({
      'fields': {
        'code': {'stringValue': code},
      },
    }),
  );
  final response = await request.close();
  await response.drain<void>();
  client.close();
  expect(response.statusCode, 200);
}

/// אותן בדיקות חוזה, מול Firebase באמולטור המקומי. תמיד האמולטור, ולא לפי
/// `NG_BACKEND`, כדי שלא ירוצו אף פעם על הפרויקט האמיתי. ההרצה: `firebase/README.md`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => startFirebase(Backend.emulator));
  accountsContract(
    () => (auth: FirebaseAuthRepository(), users: FirestoreUsersRepository()),
  );
  siteContract(
    () => (
      auth: FirebaseAuthRepository(),
      map: FirestoreMapRepository(),
      checkpoints: FirestoreCheckpointRepository(),
    ),
  );

  reportsContract(
    () => (
      auth: FirebaseAuthRepository(),
      reports: FirestoreReportsRepository(),
      checklist: FirestoreChecklistRepository(),
    ),
  );

  // בקבוצה: ה-setUp שלה מכניס שומר, ולא צריך לרוץ לפני בדיקות אחרות.
  group('patrols', () {
    patrolsContract(
      () => (
        auth: FirebaseAuthRepository(),
        patrols: FirestorePatrolRepository(),
        reports: FirestoreReportsRepository(),
        checklist: FirestoreChecklistRepository(),
      ),
    );
  });

  group('setup', () {
    setupContract(
      () => (
        auth: FirebaseAuthRepository(),
        users: FirestoreUsersRepository(),
        setup: FirebaseSetupRepository(),
        issue: _issueCode,
      ),
    );
  });

  test('the map image arrives whole, and an unknown one fails', () async {
    final auth = FirebaseAuthRepository();
    final map = FirestoreMapRepository();
    await auth.signIn(idToEmail('000000026'), idToPassword('000000026'));
    // פעמיים: מהשרת, ואז מהמטמון.
    for (var i = 0; i < 2; i++) {
      final image = await map.loadMapImage('mapImages/site') as MemoryImage;
      final decoded = await decodeImageFromList(image.bytes);
      expect((decoded.width, decoded.height), (3200, 3000));
      decoded.dispose();
    }
    await expectLater(
      map.loadMapImage('mapImages/missing'),
      throwsA(isA<DataFailure>()),
    );
  });
}
