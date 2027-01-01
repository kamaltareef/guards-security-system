import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../repositories.dart';

// שכבת ההמרה בין Firestore למודלים: המודלים (`fromDoc`, `toDoc`) מכירים רק
// `DateTime` ובתים, כמו בשרת המדומה.

/// ערך מ-Firestore: `Timestamp` ל-`DateTime` ו-`Blob` לבתים, בכל עומק. שעת שרת
/// שעוד לא הגיעה היא `null`.
Object? fromFirestore(Object? v) => switch (v) {
  Timestamp() => v.toDate(),
  Blob() => v.bytes,
  Map() => {for (final e in v.entries) e.key as String: fromFirestore(e.value)},
  List() => [for (final x in v) fromFirestore(x)],
  _ => v,
};

/// ערך ל-Firestore: ההפך מ-[fromFirestore]. `FieldValue` עובר כמו שהוא.
Object? toFirestore(Object? v) => switch (v) {
  DateTime() => Timestamp.fromDate(v),
  Uint8List() => Blob(v),
  Map() => {for (final e in v.entries) e.key as String: toFirestore(e.value)},
  List() => [for (final x in v) toFirestore(x)],
  _ => v,
};

Map<String, Object?> docFrom(Map<String, dynamic> d) =>
    fromFirestore(d)! as Map<String, Object?>;

Map<String, Object?> docTo(Map<String, Object?> d) =>
    toFirestore(d)! as Map<String, Object?>;

/// השגיאה כמו שהמסכים מכירים אותה (FR-54.10). לקודים של Auth מוסיפים את
/// הקידומת `auth/`, שיש ב-Web וחסרה בחבילה של Flutter.
Object failure(Object e) => switch (e) {
  FirebaseAuthException(:final code) => AuthFailure(
    code.startsWith('auth/') ? code : 'auth/$code',
  ),
  FirebaseException(:final code) => DataFailure(code),
  _ => e,
};

/// מריץ פעולה ומתרגם את השגיאה שלה.
Future<T> translated<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (e, st) {
    Error.throwWithStackTrace(failure(e), st);
  }
}

extension TranslatedErrors<T> on Stream<T> {
  Stream<T> translateErrors() => handleError(
    (Object e, StackTrace st) => Error.throwWithStackTrace(failure(e), st),
  );
}
