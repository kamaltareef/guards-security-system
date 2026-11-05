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
