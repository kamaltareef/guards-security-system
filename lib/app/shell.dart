import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import '../core/widgets/brand_mark.dart';
import '../core/widgets/confirm_dialog.dart';
import '../core/widgets/controls.dart';
import '../core/widgets/icons.dart';
import '../core/widgets/toast.dart';
import '../data/profile.dart';
import '../data/providers.dart';
import '../features/admin/records_view.dart';
import '../features/admin/users_view.dart';
import '../features/auth/session.dart';
import '../features/checklist/checklist_data.dart';
import '../features/checklist/checklist_view.dart';
import '../features/log/log_view.dart';
import '../features/map/map_page.dart';
import '../features/patrol/patrol_controller.dart';
import '../features/patrol/patrol_view.dart';
import '../features/reports/models.dart';
import '../features/reports/outbox.dart';
import '../features/reports/report_data.dart';
import '../features/reports/report_view.dart';
import '../features/torch/torch.dart';
import '../features/torch/torch_button.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.body);

  final String label;
  final String icon;
  final Widget body;
}

/// הלשוניות לפי הסדר. "שכבות" ו"שומרים" רק לקב"ט.
List<_Tab> _tabsFor(Profile profile, ValueChanged<ReportType> onReport) => [
  const _Tab('מפה', ShellIcons.map, MapPage()),
  _Tab('דיווח', ShellIcons.report, ReportView(profile: profile)),
  _Tab('יומן משמרת', ShellIcons.log, LogView(profile: profile)),
  _Tab(
    "צ'ק ליסט",
    ShellIcons.checklist,
    ChecklistView(profile: profile, onReport: onReport),
  ),
  if (profile.isOfficer) ...[
    _Tab('שכבות', ShellIcons.records, RecordsView(profile: profile)),
    _Tab('שומרים', ShellIcons.users, UsersView(profile: profile)),
  ],
];

/// כל המסכים נשארים בנויים (`IndexedStack`), כדי שהמצב שלהם יישמר במעבר בין
/// לשוניות.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int _tab = 0;
  late final List<_Tab> _tabs = _tabsFor(widget.profile, _openReport);

  /// `openReport` מהצ'ק ליסט: פותח את לשונית "דיווח" על הסוג.
  void _openReport(ReportType type) {
    ref.read(reportPresetProvider.notifier).request(type);
    setState(() => _tab = 1);
  }

  // שליחת דיווחים שממתינים בטלפון: בפתיחה, כשחוזרת קליטה, כשחוזרים
  // לאפליקציה, וכל דקה.
  StreamSubscription<bool>? _online;
  StreamSubscription<CorrectionNotice>? _notices;
  AppLifecycleListener? _lifecycle;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final outbox = ref.read(outboxProvider);
    void flush() => outbox.flush(widget.profile);
    // בפתיחה: אחרי שהתור נטען מהטלפון.
    outbox.ready.then((_) {
      if (mounted) flush();
    });
    _online = ref.read(networkProvider).onlineChanges().skip(1).listen((on) {
      if (on) flush();
    });
    // ברקע (גם בנעילת המסך) הפנס נכבה, ולא נדלק לבד בחזרה (FR-53.11).
    _lifecycle = AppLifecycleListener(
      onResume: flush,
      onHide: ref.read(torchControllerProvider.notifier).off,
    );
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => flush());
    // תיקון שלא נשמר (FR-48, חלק 9): הודעה, איפה שהשומר נמצא.
    _notices = outbox.notices.listen((n) => toast(correctionNoticeText(n)));
    _restorePatrol();
  }

  /// סיור שנשאר פתוח בטלפון (FR-43.9): "להמשיך" או "לסיים עכשיו".
  Future<void> _restorePatrol() async {
    final controller = ref.read(patrolControllerProvider.notifier);
    final p = await controller.restore(widget.profile);
    if (p == null || !mounted) return;
    final resume = await showConfirmDialog(
      context,
      text: 'יש סיור פתוח מ-${fmtTime(p.start)}.',
      confirm: 'להמשיך',
      cancel: 'לסיים עכשיו',
      dismissible: false,
    );
    if (!mounted) return;
    if (resume) {
      await openPatrol(context);
    } else {
      final end = await controller.endNow();
      toast(end == PatrolEnd.saved ? 'הסיור נרשם' : autoEndCancelled);
    }
  }

  @override
  void dispose() {
    _online?.cancel();
    _notices?.cancel();
    _lifecycle?.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: t.bg,
        body: Center(
          // `#app`: עד רוחב 720, ממורכז.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(dark: dark, profile: widget.profile),
                const ActivePatrolBar(),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    sizing: StackFit.expand,
                    children: [for (final tab in _tabs) tab.body],
                  ),
                ),
                _TabBar(
                  tabs: _tabs,
                  selected: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.dark, required this.profile});

  final bool dark;
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final online = ref.watch(onlineProvider).value ?? true;
    final waiting = (ref.watch(outboxEntriesProvider).value ?? const [])
        .where((e) => e.guardUid == profile.uid)
        .length;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12 + MediaQuery.paddingOf(context).top,
        16,
        12,
      ),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Row(
        // 8 ולא 12 כמו במקור: עם כפתור שלישי, במסך צר ובגופן גדול, שם האתר
        // היה מתכווץ עד שלא קוראים אותו (FR-53.16).
        spacing: 8,
        children: [
          Expanded(
            child: Row(
              spacing: 10,
              children: [
                const BrandMark(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // שורה אחת, שמתכווצת בגופן מוגדל.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'בית האריזה',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: t.ink,
                          ),
                        ),
                      ),
                      _UserLine(profile: profile, online: online),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // רחוק מ"יציאה", כדי שלחיצה בחושך לא תוציא מהחשבון (FR-53.1).
          if (ref.watch(torchControllerProvider) != TorchStatus.unavailable)
            const TorchButton(key: Key('torch-toggle')),
          GhostButton.icon(
            key: const Key('theme-toggle'),
            label: dark ? 'מעבר למצב בהיר' : 'מעבר למצב כהה',
            onPressed: () =>
                themeMode.value = dark ? ThemeMode.light : ThemeMode.dark,
            child: LineIcon(
              dark ? ShellIcons.sun : ShellIcons.moon,
              size: 20,
              color: t.ink,
            ),
          ),
          _SignOutButton(waiting: waiting),
        ],
      ),
    );
  }
}

/// "יציאה". היציאה מוחקת מהטלפון את מה שעוד לא נשלח: דיווחים עם תמונות בתור,
/// וכתיבות במטמון. לכן קודם נותנים להן להישלח, ואם נשארו שואלים (FR-54.16).
/// במקור `window.confirm`, ורק על התור.
class _SignOutButton extends ConsumerStatefulWidget {
  const _SignOutButton({required this.waiting});

  /// כמה דיווחים עם תמונות בתור.
  final int waiting;

  @override
  ConsumerState<_SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends ConsumerState<_SignOutButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => GhostButton(
    key: const Key('sign-out'),
    onPressed: _logout,
    child: const Text('יציאה'),
  );

  Future<void> _logout() async {
    if (_busy) return;
    _busy = true;
    try {
      final unsent = await _hasUnsent();
      if (!mounted) return;
      final text = unsentText(reports: widget.waiting, other: unsent);
      if (text != null) {
        final ok = await showConfirmDialog(
          context,
          text: text,
          confirm: 'יציאה',
          danger: true,
        );
        if (!ok || !mounted) return;
      }
      await ref.read(signOutProvider)();
    } finally {
      _busy = false;
    }
  }

  /// האם נשארו כתיבות במטמון. בלי קליטה אין למה לחכות, וגם סיור פעיל, שמסתיים
  /// ביציאה, לא יגיע לשרת.
  Future<bool> _hasUnsent() async {
    final cache = ref.read(localCacheProvider);
    final online = ref.read(networkProvider).online;
    if (!online && ref.read(patrolControllerProvider) != null) return true;
    if (await cache.settle(const Duration(milliseconds: 500))) return false;
    if (!online) return true;
    toast('רגע, שולחים את מה שנשאר…');
    return !await cache.settle(const Duration(seconds: 10));
  }
}

/// מה יימחק ביציאה, או `null` כשהכול נשלח. [reports]: דיווחים עם תמונות בתור.
/// [other]: כתיבות אחרות שממתינות.
String? unsentText({required int reports, required bool other}) {
  const end = 'יציאה תמחק אותם מהטלפון. לצאת בכל זאת?';
  if (reports == 0) {
    return other ? 'יש פרטים ששמרת ועוד לא נשלחו. $end' : null;
  }
  final what = reports == 1 ? 'דיווח אחד' : '$reports דיווחים';
  return 'יש $what עם תמונות${other ? ' ופרטים נוספים' : ''} '
      'שעוד לא נשלחו. $end';
}

/// השם והתפקיד, ו"אין קליטה". כשאין מקום השם מתקצר, ו"אין קליטה" נשאר
/// (FR-53.17). במסך צר ובגופן גדול הוא מתכווץ לרוחב השורה.
class _UserLine extends StatelessWidget {
  const _UserLine({required this.profile, required this.online});

  final Profile profile;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 13, color: context.tokens.muted);
    return LayoutBuilder(
      builder: (context, c) => Row(
        children: [
          Flexible(
            child: Text(
              '${profile.name}, ${profile.role.label}',
              key: const Key('header-user'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          if (!online)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  ' · אין קליטה',
                  key: const Key('header-offline'),
                  maxLines: 1,
                  softWrap: false,
                  style: style,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.tabs,
    required this.selected,
    required this.onSelect,
  });

  final List<_Tab> tabs;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.line)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: _TabButton(
                tab: tabs[i],
                crowded: tabs.length == 6,
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.crowded,
    required this.selected,
    required this.onTap,
  });

  final _Tab tab;

  /// שש לשוניות: גופן 11.5 בלי שבירת שורה, ופחות ריווח.
  final bool crowded;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected ? t.ink : t.muted;
    return Semantics(
      button: true,
      selected: selected,
      child: Tappable(
        onTap: onTap,
        child: Stack(
          // בלי זה העמודה מתכווצת לרוחב הטקסט ונצמדת לתחילת התא.
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                crowded ? 2 : 4,
                10,
                crowded ? 2 : 4,
                12,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 3,
                children: [
                  LineIcon(tab.icon, size: 22, color: color),
                  // בגופן מוגדל הטקסט מתכווץ, ולא נמשך לתוך הלשונית שלידו.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: crowded ? 11.5 : 13,
                        color: color,
                        fontWeight: selected
                            ? FontWeight.w500
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Positioned.fill(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: FractionallySizedBox(
                    widthFactor: 0.44, // 28% מכל צד
                    child: Container(
                      height: 3,
                      decoration: const BoxDecoration(
                        color: AppTokens.signal,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
