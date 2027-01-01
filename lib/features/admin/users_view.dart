import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/ids.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import 'users_data.dart';

// הלשונית "שומרים" (`UsersView.tsx` ו-`UserSheets.tsx` בסעיף 5.9), לקב"ט.

/// `useUsers()`: ממוינים לפי שם.
final usersProvider = StreamProvider<List<Profile>>((ref) {
  ref.reloadPerUser();
  return ref.watch(usersRepositoryProvider).watchUsers();
});

/// `useAudit(20)`.
final auditProvider = StreamProvider<List<AuditEntry>>((ref) {
  ref.reloadPerUser();
  return ref.watch(usersRepositoryProvider).watchAudit();
});

/// הפעולות של `api.ts`.
final userAdminProvider = Provider<UserAdmin>(
  (ref) => UserAdmin(
    auth: ref.watch(authRepositoryProvider),
    users: ref.watch(usersRepositoryProvider),
    network: ref.watch(networkProvider),
  ),
);

class UsersView extends ConsumerWidget {
  const UsersView({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final users = ref.watch(usersProvider);
    // שגיאה ב"שינויים אחרונים" מציגה רשימה ריקה, בלי הודעה (פער 35).
    final audit = ref.watch(auditProvider).value ?? const <AuditEntry>[];
    final list = users.value ?? const <Profile>[];
    final active = list.where((u) => u.active).toList();
    final inactive = list.where((u) => !u.active).toList();
    return SingleChildScrollView(
      key: const Key('users-view'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          // `.head-row`
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  'שומרים',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: t.ink,
                  ),
                ),
              ),
              GhostButton(
                key: const Key('add-user'),
                onPressed: () => _add(context),
                child: const Text('+ רישום שומר'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'רק מי שרשום כאן יכול להיכנס למערכת.',
            style: TextStyle(fontSize: 15, color: t.muted),
          ),
          const SizedBox(height: 18),
          if (users.isLoading && !users.hasValue)
            const _Empty('טוען…')
          else if (users.hasError && !users.hasValue)
            const _Empty('לא הצלחנו לטעון את רשימת השומרים.'),
          if (active.isNotEmpty) _Day('פעילים (${active.length})'),
          for (final u in active) _row(context, u),
          if (inactive.isNotEmpty) _Day('לא פעילים (${inactive.length})'),
          for (final u in inactive) _row(context, u),
          if (audit.isNotEmpty) ...[
            const SizedBox(height: 28 - 18),
            const _Day('שינויים אחרונים'),
            for (final a in audit) _AuditRow(a),
          ],
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final name = await showAppSheet<String>(
      context,
      (_) => AddUserForm(profile: profile),
    );
    if (name != null) toast('$name נרשם/ה');
  }

  Widget _row(BuildContext context, Profile u) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        child: Tappable(
          key: Key('user-${u.uid}'),
          radius: 12,
          onTap: () => showAppSheet<void>(
            context,
            (_) => UserCard(uid: u.uid, profile: profile),
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                _Avatar(u.name),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: t.ink,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            AppTag(u.role.label),
                            if (u.uid == profile.uid) const AppTag('אני'),
                            if (!u.active)
                              const AppTag('לא פעיל', kind: TagKind.off),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.avatar`: ראשי תיבות בעיגול. 34, ובכרטיס 40.
class _Avatar extends StatelessWidget {
  const _Avatar(this.name, {this.large = false});

  final String name;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = large ? 40.0 : 34.0;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: t.surface2,
          shape: BoxShape.circle,
          border: Border.all(color: t.line),
        ),
        child: Text(
          initials(name),
          style: TextStyle(
            fontSize: large ? 16 : 14,
            fontWeight: FontWeight.w700,
            color: t.ink,
          ),
        ),
      ),
    );
  }
}

/// `.day`.
class _Day extends StatelessWidget {
  const _Day(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: context.tokens.muted,
      ),
    ),
  );
}

/// `.audit li`: `{פעולה}: {יעד} (על ידי {מבצע})`, ותאריך ושעה.
class _AuditRow extends StatelessWidget {
  const _AuditRow(this.a);

  final AuditEntry a;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final at = a.at;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: a.actionLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: ': ${a.targetName} '),
                  TextSpan(
                    text: '(על ידי ${a.actorName})',
                    style: TextStyle(color: t.muted),
                  ),
                ],
              ),
              style: TextStyle(fontSize: 14, color: t.ink),
            ),
          ),
          if (at != null)
            Text(
              '${fmtDate(at)} ${fmtTime(at)}',
              style: TextStyle(
                fontSize: 14,
                color: t.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

/// `.empty`.
class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
    child: Text(
      text,
      key: const Key('users-message'),
      textAlign: TextAlign.center,
      style: TextStyle(color: context.tokens.muted),
    ),
  );
}

// ---- חלוניות ----

/// `.field`: כותרת (500, רווח 8), ואחרי השדה רווח של 18.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: context.tokens.ink,
          ),
        ),
        child,
      ],
    ),
  );
}

/// `.err`: תמיד תופס שורה, כדי שהכפתור לא יקפוץ.
class _Error extends StatelessWidget {
  const _Error(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 14 * 1.5),
        child: Text(
          text,
          key: const Key('user-error'),
          style: const TextStyle(fontSize: 14, color: AppTokens.danger),
        ),
      ),
    ),
  );
}

/// כותרת של חלונית: `.section-title` ו-`.lead`.
Widget _sheetTitle(BuildContext context, String title, String lead) {
  final t = context.tokens;
  return Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: t.ink,
          ),
        ),
        Text(lead, style: TextStyle(fontSize: 15, color: t.muted)),
      ],
    ),
  );
}

/// `RolePicker`: שני כפתורים בשני טורים (`.roles`).
class _RolePicker extends StatelessWidget {
  const _RolePicker({
    required this.value,
    required this.onChanged,
    this.disabled = false,
  });

  final Role value;
  final ValueChanged<Role> onChanged;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      spacing: 8,
      children: [
        for (final r in Role.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: value == r,
              enabled: !disabled,
              child: Tappable(
                key: Key('role-${r.value}'),
                radius: 12,
                onTap: disabled ? null : () => onChanged(r),
                child: Opacity(
                  opacity: disabled ? 0.45 : 1,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.surface,
                      border: Border.all(
                        color: value == r ? t.ink : t.line,
                        width: value == r ? 3 : 1.5,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    // גובה כמו כפתור עם סיכה של 30.
                    constraints: const BoxConstraints(minHeight: 30 + 24 + 3),
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      r.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: t.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// `AddUserForm`: נבנה מחדש בכל פתיחה. בהצלחה נסגר עם השם.
class AddUserForm extends ConsumerStatefulWidget {
  const AddUserForm({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<AddUserForm> createState() => _AddUserFormState();
}

class _AddUserFormState extends ConsumerState<AddUserForm> {
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _phone = TextEditingController();
  Role _role = Role.guard;
  String _err = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _id.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final checked = checkNewUser(
      name: _name.text,
      idNumber: _id.text,
      phone: _phone.text,
      role: _role,
    );
    final user = checked.user;
    if (user == null) return setState(() => _err = checked.err);
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await ref.read(userAdminProvider).createUser(widget.profile, user);
      if (mounted) Navigator.of(context).pop(user.name);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = errorMessage(e);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        key: const Key('add-user-form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetTitle(
            context,
            'רישום שומר',
            'מרגע הרישום אפשר להיכנס עם תעודת הזהות.',
          ),
          _Field(
            label: 'שם מלא',
            child: AppInput(
              key: const Key('new-name'),
              controller: _name,
              maxLength: maxNameLength,
              onChanged: (_) {},
            ),
          ),
          _Field(
            label: 'תעודת זהות',
            child: AppInput(
              key: const Key('new-id'),
              controller: _id,
              maxLength: 9,
              digits: true,
              keyboardType: TextInputType.number,
              onChanged: (_) {},
            ),
          ),
          _Field(
            label: 'טלפון נייד',
            child: AppInput(
              key: const Key('new-phone'),
              controller: _phone,
              maxLength: 14,
              digits: true,
              hint: '050-1234567',
              keyboardType: TextInputType.phone,
              onChanged: (_) {},
            ),
          ),
          _Field(
            label: 'תפקיד',
            child: _RolePicker(
              value: _role,
              onChanged: (r) => setState(() => _role = r),
            ),
          ),
          _Error(_err),
          PrimaryButton(
            key: const Key('new-submit'),
            text: _busy ? 'רושם…' : 'רישום',
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}

/// `UserCard`: נבנה מחדש בכל פתיחה, כך שאישור ההשבתה לא נשאר (תקלה 2). נשאר
/// פתוח אחרי שמירה, ומתעדכן מהרשימה החיה (פער 36).
class UserCard extends ConsumerStatefulWidget {
  const UserCard({super.key, required this.uid, required this.profile});

  final String uid;
  final Profile profile;

  @override
  ConsumerState<UserCard> createState() => _UserCardState();
}

class _UserCardState extends ConsumerState<UserCard> {
  /// `null` = נטען. "—" אם לא הצלחנו.
  String? _idNumber;
  String _savedPhone = '';
  final _phone = TextEditingController();
  late final TextEditingController _name;
  Role? _role;
  bool _confirm = false;
  String _err = '';
  bool _busy = false;

  Profile? get _user {
    for (final u in ref.read(usersProvider).value ?? const <Profile>[]) {
      if (u.uid == widget.uid) return u;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final user = _user;
    _name = TextEditingController(text: user?.name ?? '');
    _role = user?.role;
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(usersRepositoryProvider).loadPrivate(widget.uid);
      if (!mounted) return;
      setState(() {
        _idNumber = p?.idNumber ?? '—';
        _savedPhone = p?.phone ?? '';
        _phone.text = _savedPhone.isEmpty ? '' : fmtPhone(_savedPhone);
      });
    } catch (_) {
      if (mounted) setState(() => _idNumber = '—');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _err = errorMessage(e));
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _confirm = false;
    });
  }

  void _save(Profile user) {
    final problem = checkEdit(name: _name.text, phone: _phone.text);
    if (problem.isNotEmpty) return setState(() => _err = problem);
    final changed = phoneChanged(_phone.text, _savedPhone);
    // אחרי הבדיקה: נייד תקין, או ריק (מחיקה).
    final mobile = changed ? normalizeIsraeliMobile(_phone.text) ?? '' : null;
    _run(() async {
      await ref
          .read(userAdminProvider)
          .updateUser(
            widget.profile,
            user,
            name: _name.text.trim(),
            role: _role ?? user.role,
            phone: mobile,
          );
      if (mobile != null && mounted) setState(() => _savedPhone = mobile);
      toast('הפרטים נשמרו');
    });
  }

  void _toggleActive(Profile user) {
    if (user.active && !_confirm) return setState(() => _confirm = true);
    _run(() async {
      await ref
          .read(userAdminProvider)
          .setUserActive(widget.profile, user, !user.active);
      toast(user.active ? 'המשתמש הושבת' : 'המשתמש הופעל מחדש');
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    ref.watch(usersProvider);
    final user = _user;
    // המשתמש נעלם מהרשימה: החלונית ריקה, כמו במקור.
    if (user == null) return const SizedBox(height: 40);
    final isMe = user.uid == widget.profile.uid;
    final role = _role ?? user.role;
    final changed = cardChanged(
      user,
      name: _name.text,
      role: role,
      phone: _phone.text,
      savedPhone: _savedPhone,
    );
    final loaded = _idNumber != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        key: const Key('user-card'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // `.card-head`
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              spacing: 12,
              children: [
                _Avatar(user.name, large: true),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: t.ink,
                        ),
                      ),
                      Text(
                        '${user.role.label}${user.active ? '' : ', לא פעיל'}',
                        key: const Key('user-card-role'),
                        style: TextStyle(fontSize: 14, color: t.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // `dl.facts`
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Table(
              columnWidths: const {
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
              },
              children: [
                _fact(
                  context,
                  'תעודת זהות',
                  _Digits(_idNumber ?? '…', key: const Key('user-id')),
                ),
                _fact(
                  context,
                  'טלפון',
                  _savedPhone.isNotEmpty
                      ? Tappable(
                          key: const Key('user-phone'),
                          radius: 4,
                          // בלי אפליקציית חיוג `launchUrl` נכשל; כמו קישור
                          // `tel:` בדפדפן, לא קורה כלום.
                          onTap: () =>
                              launchUrl(Uri(scheme: 'tel', path: _savedPhone))
                                  .then((_) {}, onError: (Object _) {}),
                          child: _Digits(fmtPhone(_savedPhone), link: true),
                        )
                      : Text(
                          loaded ? 'לא נרשם' : '…',
                          key: const Key('user-phone'),
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: t.ink,
                          ),
                        ),
                ),
              ],
            ),
          ),
          _Field(
            label: 'שם מלא',
            child: AppInput(
              key: const Key('edit-name'),
              controller: _name,
              maxLength: maxNameLength,
              onChanged: (_) => setState(() {}),
            ),
          ),
          _Field(
            label: 'טלפון נייד',
            child: AppInput(
              key: const Key('edit-phone'),
              controller: _phone,
              maxLength: 14,
              digits: true,
              hint: '050-1234567',
              keyboardType: TextInputType.phone,
              onChanged: (_) => setState(() {}),
            ),
          ),
          _Field(
            label: 'תפקיד',
            child: _RolePicker(
              value: role,
              disabled: isMe,
              onChanged: (r) => setState(() => _role = r),
            ),
          ),
          _Error(_err),
          if (changed)
            PrimaryButton(
              key: const Key('edit-save'),
              text: 'שמירת שינויים',
              onPressed: _busy ? null : () => _save(user),
            ),
          if (isMe)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(
                'את התפקיד וההשבתה של עצמך משנה קב"ט אחר.',
                style: TextStyle(fontSize: 15, color: t.muted),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: SecondaryButton(
                key: const Key('toggle-active'),
                text: !user.active
                    ? 'הפעלה מחדש'
                    : _confirm
                    ? 'לחצו שוב לאישור השבתה'
                    : 'השבתה (חוסם גישה מיד)',
                danger: user.active,
                onPressed: _busy ? null : () => _toggleActive(user),
              ),
            ),
        ],
      ),
    );
  }

  TableRow _fact(BuildContext context, String label, Widget value) => TableRow(
    children: [
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 16, bottom: 8),
        child: Text(
          label,
          style: TextStyle(fontSize: 14, color: context.tokens.muted),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        // `dd.digits` עם `text-align: start` משמאל לימין: צמוד לשמאל.
        child: Align(alignment: Alignment.centerLeft, child: value),
      ),
    ],
  );
}

/// `.digits` בתוך `dd`: משמאל לימין, מרווח `.12em`, 500. קישור: קו תחתון.
class _Digits extends StatelessWidget {
  const _Digits(this.text, {super.key, this.link = false});

  final String text;
  final bool link;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      text,
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontWeight: FontWeight.w500,
        color: t.ink,
        letterSpacing: 16 * 0.12,
        fontFeatures: const [FontFeature.tabularFigures()],
        decoration: link ? TextDecoration.underline : null,
        decorationColor: t.ink,
      ),
    );
  }
}
