// איזה שרת פועל (FR-54.1). נקבע בבנייה, ורק `providers.dart` ו-`main.dart`
// קוראים את זה. אף מסך לא יודע מה נבחר.

enum Backend {
  /// שרת מדומה בזיכרון. ברירת המחדל: `flutter run` וכל הבדיקות.
  mock,

  /// Firebase מקומי במחשב: `--dart-define=NG_BACKEND=emulator`.
  emulator,

  /// הפרויקט האמיתי: `--dart-define-from-file=firebase.local.json`.
  firebase;

  /// ערך לא מוכר עוצר, כדי ששגיאת כתיב לא תפעיל בשקט שרת אחר.
  static Backend parse(String value) => values.firstWhere(
    (b) => b.name == value,
    orElse: () => throw StateError(
      'NG_BACKEND="$value" לא מוכר. אפשר: mock, emulator, firebase.',
    ),
  );

  static Backend fromEnvironment() =>
      parse(const String.fromEnvironment('NG_BACKEND', defaultValue: 'mock'));
}

/// ערכי החיבור לפרויקט. בלי `google-services.json`: הם מגיעים מקובץ מקומי
/// שלא נכנס ל-Git (`firebase.local.example.json` מראה את המבנה).
class FirebaseConfig {
  const FirebaseConfig({
    required this.apiKey,
    required this.appId,
    required this.messagingSenderId,
    required this.projectId,
  });

  final String apiKey;
  final String appId;
  final String messagingSenderId;
  final String projectId;

  /// לאמולטור אין צורך בפרויקט. מזהה עם הקידומת `demo-` מבטיח שלא תצא בקשה
  /// לשום פרויקט אמיתי.
  static const emulator = FirebaseConfig(
    apiKey: 'demo-key',
    appId: '1:1234567890:android:0000000000000001',
    messagingSenderId: '1234567890',
    projectId: 'demo-nightguard',
  );

  static const _environment = FirebaseConfig(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_APP_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
  );

  /// ההגדרות של [backend]. בלי הגדרות לפרויקט האמיתי עוצרים, ולא עוברים בשקט
  /// לשרת המדומה (FR-54.2).
  static FirebaseConfig of(
    Backend backend, {
    FirebaseConfig environment = _environment,
  }) {
    if (backend == Backend.emulator) return emulator;
    final missing = [
      if (environment.apiKey.isEmpty) 'FIREBASE_API_KEY',
      if (environment.appId.isEmpty) 'FIREBASE_APP_ID',
      if (environment.messagingSenderId.isEmpty) 'FIREBASE_MESSAGING_SENDER_ID',
      if (environment.projectId.isEmpty) 'FIREBASE_PROJECT_ID',
    ];
    if (missing.isNotEmpty) {
      throw StateError(
        'NG_BACKEND=firebase בלי הגדרות חיבור. חסר: ${missing.join(', ')}. '
        'מריצים עם --dart-define-from-file=firebase.local.json.',
      );
    }
    return environment;
  }
}
