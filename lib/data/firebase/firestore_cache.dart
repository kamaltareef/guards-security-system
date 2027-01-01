import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../repositories.dart';

/// המטמון של Firestore בטלפון.
class FirestoreCache implements LocalCache {
  FirestoreCache({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<bool> settle(Duration wait) async {
    try {
      await _db.waitForPendingWrites().timeout(wait);
      return true;
    } on TimeoutException {
      return false;
    } on FirebaseException {
      return false;
    }
  }

  /// אפשר למחוק רק כש-Firestore סגור. אחרי הסגירה הפעולה הבאה פותחת אותו
  /// מחדש, עם אותן הגדרות. אם מישהו פתח אותו בין הסגירה למחיקה, שוב.
  @override
  Future<void> clear() async {
    for (var left = 3; ; left--) {
      await _db.terminate();
      try {
        return await _db.clearPersistence();
      } on FirebaseException {
        if (left == 1) rethrow;
      }
    }
  }
}
