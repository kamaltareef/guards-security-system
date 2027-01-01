import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/backend.dart';
import 'package:guards_security_system/data/firebase/firebase_auth_repository.dart';
import 'package:guards_security_system/data/firebase/firebase_start.dart';
import 'package:guards_security_system/data/firebase/firestore_users_repository.dart';
import 'package:integration_test/integration_test.dart';

import '../test/contract/accounts_contract.dart';

/// אותן בדיקות חוזה, מול Firebase באמולטור המקומי. תמיד האמולטור, ולא לפי
/// `NG_BACKEND`, כדי שלא ירוצו אף פעם על הפרויקט האמיתי. ההרצה: `firebase/README.md`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => startFirebase(Backend.emulator));
  accountsContract(
    () => (auth: FirebaseAuthRepository(), users: FirestoreUsersRepository()),
  );
}
