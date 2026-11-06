// `users/{uid}`, בשמות השדות של המפרט (חלק 4). כמו `src/lib/types.ts`.

enum Role {
  guard('guard', 'שומר'),
  officer('officer', 'קב"ט');

  const Role(this.value, this.label);

  /// הערך שנשמר ב-Firestore.
  final String value;

  /// `ROLE_NAMES`.
  final String label;

  static Role? parse(Object? value) {
    for (final r in values) {
      if (r.value == value) return r;
    }
    return null;
  }
}

class Profile {
  const Profile({
    required this.uid,
    required this.name,
    required this.role,
    required this.active,
  });

  final String uid;
  final String name;
  final Role role;
  final bool active;

  bool get isOfficer => role == Role.officer;

  /// `toProfile`: `active` הוא `true` רק אם הערך בדיוק `true`.
  factory Profile.fromDoc(String uid, Map<String, Object?> d) => Profile(
    uid: uid,
    name: d['name'] as String? ?? '',
    role: Role.parse(d['role']) ?? Role.guard,
    active: d['active'] == true,
  );

  Profile copyWith({String? name, Role? role, bool? active}) => Profile(
    uid: uid,
    name: name ?? this.name,
    role: role ?? this.role,
    active: active ?? this.active,
  );
}

/// `userPrivate/{uid}`: רק הקב"ט קורא. `phone` יכול לחסור.
class UserPrivate {
  const UserPrivate({required this.idNumber, this.phone});

  final String idNumber;

  /// `05XXXXXXXX`, או `null` אם לא נרשם.
  final String? phone;
}

enum AuditAction {
  create('user.create', 'רישום'),
  update('user.update', 'עדכון פרטים'),
  deactivate('user.deactivate', 'השבתה'),
  activate('user.activate', 'הפעלה מחדש');

  const AuditAction(this.value, this.label);

  /// הערך ב-Firestore.
  final String value;

  /// `ACTION_NAMES`.
  final String label;
}

/// `audit/{id}` כמו שהוא נכתב: `at` הוא שעת השרת.
class AuditWrite {
  const AuditWrite({
    required this.action,
    required this.actorUid,
    required this.actorName,
    required this.targetUid,
    required this.targetName,
  });

  final AuditAction action;
  final String actorUid;
  final String actorName;
  final String targetUid;
  final String targetName;

  Map<String, Object?> toDoc() => {
    'action': action.value,
    'actorUid': actorUid,
    'actorName': actorName,
    'targetUid': targetUid,
    'targetName': targetName,
  };
}

/// שורה ב"שינויים אחרונים". `action` הוא הערך הגולמי, כדי להציג גם פעולה לא
/// מוכרת (פער 35).
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.actorName,
    required this.targetName,
    this.at,
  });

  final String id;
  final String action;
  final String actorName;
  final String targetName;
  final DateTime? at;

  /// `ACTION_NAMES[a.action] ?? a.action`.
  String get actionLabel {
    for (final a in AuditAction.values) {
      if (a.value == action) return a.label;
    }
    return action;
  }
}
