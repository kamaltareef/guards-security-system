import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../backend.dart';

/// המחשב כמו שהטלפון רואה אותו: `adb reverse tcp:9099 tcp:9099`, וכן 8080.
const _emulatorHost = '127.0.0.1';
const _authPort = 9099;
const _firestorePort = 8080;

/// אתחול לפני `runApp`. לשרת המדומה אין מה לאתחל.
Future<void> startFirebase(Backend backend) async {
  if (backend == Backend.mock) return;
  final config = FirebaseConfig.of(backend);
  final app = await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: config.apiKey,
      appId: config.appId,
      messagingSenderId: config.messagingSenderId,
      projectId: config.projectId,
    ),
  );
  final firestore = FirebaseFirestore.instanceFor(app: app);
  // המטמון בטלפון: קריאה וכתיבה גם בלי קליטה (FR-54.13).
  firestore.settings = const Settings(persistenceEnabled: true);
  if (backend == Backend.emulator) {
    firestore.useFirestoreEmulator(
      _emulatorHost,
      _firestorePort,
      automaticHostMapping: false,
    );
    await FirebaseAuth.instanceFor(app: app)
        .useAuthEmulator(_emulatorHost, _authPort, automaticHostMapping: false);
  }
}
