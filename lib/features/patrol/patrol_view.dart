import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../checklist/checklist_data.dart';
import '../reports/report_form_parts.dart';
import '../torch/torch.dart';
import '../torch/torch_button.dart';
import 'patrol_controller.dart';
import 'patrol_data.dart';
import 'patrol_scanner.dart';
import 'patrol_store.dart';
import 'scan_feedback.dart';

// דף הסיור (S-20), הסיכום בסוף (FR-43.11), והפס "סיור פעיל" (FR-43.6).

/// "התחלת סיור" מהצ'ק ליסט או מלשונית הדיווח (FR-43.19): בודק שאפשר, פותח
/// את המצלמה, והסיור מתחיל בסריקת ברקוד ההתחלה. אחר כך דף הסיור.
Future<void> startPatrol(
  BuildContext context,
  WidgetRef ref,
  Profile profile, {
  String? itemId,
}) async {
  final controller = ref.read(patrolControllerProvider.notifier);
  final problem = await controller.canStart();
  if (!context.mounted) return;
  if (problem != null) {
    toast(problem);
    return;
  }
  final torch = ref.read(torchControllerProvider.notifier);
  final started = await torch.duringScan<bool>(() async {
    if (!context.mounted) return null;
    return openScanner<bool>(
      context,
      hint: scanStartHint,
      onCode: (read) async {
        final problem = await controller.start(
          profile,
          code: read.code,
          itemId: itemId,
        );
        final kind = feedbackForStart(problem);
        if (problem == null) return ScanVerdict(kind, true);
        toast(problem);
        return ScanVerdict.stay(kind);
      },
    );
  });
  if (started == true && context.mounted) await openPatrol(context);
}

/// "סריקת נקודה" בסיור הפעיל (FR-44.5 – FR-44.7, FR-43.20). נקודה: הודעה
/// וחזרה לדף הסיור. ברקוד הסיום שמר: חזרה ללשונית. הרטט והצליל במסך הסריקה,
/// לפי [feedbackForScan] (FR-52).
Future<void> scanInPatrol(BuildContext context, WidgetRef ref) async {
  final torch = ref.read(torchControllerProvider.notifier);
  final result = await torch.duringScan<ScanOutcome>(() async {
    if (!context.mounted) return null;
    return openScanner<ScanOutcome>(
      context,
      hint: scanPointHint,
      onCode: (read) => _onPatrolCode(ref, read),
    );
  });
  if (result is ScanSaved && context.mounted) {
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

Future<ScanVerdict<ScanOutcome>> _onPatrolCode(
  WidgetRef ref,
  CodeRead read,
) async {
  final outcome = await ref
      .read(patrolControllerProvider.notifier)
      .scan(read.code, method: read.method);
  final kind = feedbackForScan(outcome);
  switch (outcome) {
    case ScanOk(:final checkpoint):
      final s = ref.read(patrolControllerProvider)?.scanOf(checkpoint.id);
      toast(
        '${checkpoint.name} נסרק'
        '${s == null ? '' : ' · ${fmtTime(s.time)}'}',
      );
      return ScanVerdict(kind, outcome);
    case ScanSaved(:final queued):
      toast(queued ? patrolQueued : 'הסיור נרשם');
      return ScanVerdict(kind, outcome);
    case ScanError(:final message):
      toast(message);
      return ScanVerdict.stay(kind);
    case ScanEnd():
      return ScanVerdict.stay(kind);
  }
}

const patrolQueued = 'אין קליטה. הסיור נשמר בטלפון ויישלח כשתחזור';

/// פותח את דף הסיור הפעיל.
Future<void> openPatrol(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PatrolPage()));

/// מתעדכן כל שנייה: הזמן מתחילת הסיור.
class _Elapsed extends ConsumerStatefulWidget {
  const _Elapsed({required this.start, required this.builder});

  final DateTime start;
  final Widget Function(String elapsed) builder;

  @override
  ConsumerState<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends ConsumerState<_Elapsed> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.read(clockProvider)();
    return widget.builder(fmtElapsed(now.difference(widget.start)));
  }
}

/// "סיור פעיל · {זמן}" מתחת לכותרת, בכל הלשוניות (FR-43.6).
class ActivePatrolBar extends ConsumerWidget {
  const ActivePatrolBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(patrolControllerProvider);
    if (p == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      child: Tappable(
        key: const Key('patrol-bar'),
        onTap: () => openPatrol(context),
        child: Container(
          color: AppTokens.signal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: _Elapsed(
                  start: p.start,
                  builder: (e) => Text(
                    'סיור פעיל · ${ltr(e)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTokens.signalInk,
                    ),
                  ),
                ),
              ),
              Text(
                '${p.scans.length}/${p.expected.length}',
                style: const TextStyle(
                  color: AppTokens.signalInk,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// S-20: סיור פעיל.
class PatrolPage extends ConsumerStatefulWidget {
  const PatrolPage({super.key});

  @override
  ConsumerState<PatrolPage> createState() => _PatrolPageState();
}

class _PatrolPageState extends ConsumerState<PatrolPage> {
  Future<void> _scan() => scanInPatrol(context, ref);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = ref.watch(patrolControllerProvider);
    if (p == null) {
      // הסיור נגמר (נשמר, בוטל, או הסתיים לבד) כשהדף פתוח.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
      return Scaffold(backgroundColor: t.bg);
    }
    return Scaffold(
      key: const Key('patrol-page'),
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(
              // הדף מכסה את הכותרת, ודווקא כאן הולכים בחושך (Q-FL-4).
              action:
                  ref.watch(torchControllerProvider) == TorchStatus.unavailable
                  ? null
                  : const TorchButton(key: Key('patrol-torch')),
              title: _Elapsed(
                start: p.start,
                builder: (e) => Text(
                  'סיור פעיל · ${ltr(e)}',
                  key: const Key('patrol-title'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: t.ink,
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${p.scans.length} מתוך ${p.expected.length} נקודות ביקורת',
                      key: const Key('patrol-count'),
                      style: TextStyle(fontSize: 15, color: t.muted),
                    ),
                    const SizedBox(height: 18),
                    const FormLabel('נקודות ביקורת'),
                    _CheckpointList(patrol: p),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                spacing: 14,
                children: [
                  _ScanButton(
                    key: const Key('patrol-scan'),
                    onPressed: _scan,
                  ),
                  SecondaryButton(
                    key: const Key('patrol-end'),
                    text: 'סיום סיור',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PatrolSummary(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "סריקת נקודה": עיגול צהוב עם סימן QR (בקשת המשתמש). הטקסט נשאר לקורא מסך.
class _ScanButton extends StatelessWidget {
  const _ScanButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'סריקת נקודה',
      child: Tappable.circle(
        onTap: onPressed,
        child: Container(
          width: 100,
          height: 100,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppTokens.signal,
            shape: BoxShape.circle,
          ),
          child: const LineIcon(
            ShellIcons.qr,
            size: 50,
            color: AppTokens.signalInk,
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, this.action});

  final Widget title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(
        spacing: 8,
        children: [
          Expanded(child: title),
          ?action,
          GhostButton(
            key: const Key('patrol-back'),
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('חזרה'),
          ),
        ],
      ),
    );
  }
}

/// ✓ שם · שעה, או ○ שם.
class _CheckpointList extends StatelessWidget {
  const _CheckpointList({required this.patrol});

  final ActivePatrol patrol;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          for (var i = 0; i < patrol.expected.length; i++)
            () {
              final e = patrol.expected[i];
              final s = patrol.scanOf(e.id);
              return Container(
                key: Key('cp-${e.id}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : Border(top: BorderSide(color: t.line)),
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    Text(
                      s == null ? '○' : '✓',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: s == null ? t.muted : AppTokens.ok,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        s == null ? e.name : '${e.name} · ${fmtTime(s.time)}',
                        style: TextStyle(color: s == null ? t.muted : t.ink),
                      ),
                    ),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
}

/// הסיכום של "סיום סיור" (FR-43.11, FR-43.18). השמירה בברקוד הסיום
/// (FR-43.20); כאן רואים מה חסר, או מבטלים.
class PatrolSummary extends ConsumerStatefulWidget {
  const PatrolSummary({super.key});

  @override
  ConsumerState<PatrolSummary> createState() => _PatrolSummaryState();
}

class _PatrolSummaryState extends ConsumerState<PatrolSummary> {
  bool _confirmCancel = false;

  void _toShell() {
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _cancel() async {
    if (!_confirmCancel) {
      setState(() => _confirmCancel = true);
      return;
    }
    await ref.read(patrolControllerProvider.notifier).cancel();
    toast('הסיור בוטל ולא נרשם');
    _toShell();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = ref.watch(patrolControllerProvider);
    if (p == null) return Scaffold(backgroundColor: t.bg);
    final now = ref.read(clockProvider)();

    Widget row(String k, String v, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: TextStyle(color: t.muted)),
          ),
          Text(
            v,
            key: key,
            style: TextStyle(color: t.ink),
          ),
        ],
      ),
    );

    return Scaffold(
      key: const Key('patrol-summary'),
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(
              title: Text(
                'סיום סיור',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: t.ink,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    row('משך', ltr(fmtElapsed(now.difference(p.start)))),
                    row('מרחק', 'בלי מסלול'),
                    row(
                      'נקודות ביקורת',
                      '${p.scans.length} מתוך ${p.expected.length}',
                      key: const Key('summary-count'),
                    ),
                    const SizedBox(height: 12),
                    for (final s in p.scans)
                      Text(
                        '✓ ${s.name} · ${fmtTime(s.time)}',
                        style: TextStyle(color: t.ink),
                      ),
                    if (!p.complete) ...[
                      const SizedBox(height: 12),
                      Text(
                        missingText(p.missing),
                        key: const Key('summary-missing'),
                        style: const TextStyle(color: AppTokens.danger),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'סרקו את ברקוד הסיום כדי לשמור את הסיור.',
                      key: const Key('summary-hint'),
                      style: TextStyle(color: t.muted),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                spacing: 8,
                children: [
                  PrimaryButton(
                    key: const Key('summary-scan'),
                    text: 'סריקת ברקוד הסיום',
                    onPressed: () => scanInPatrol(context, ref),
                  ),
                  SecondaryButton(
                    key: const Key('summary-back'),
                    text: 'חזרה לסיור',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  SecondaryButton(
                    key: const Key('summary-cancel'),
                    text: _confirmCancel
                        ? 'לחצו שוב כדי לבטל את הסיור'
                        : 'ביטול הסיור',
                    danger: true,
                    onPressed: _cancel,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
