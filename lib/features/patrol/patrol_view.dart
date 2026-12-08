import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../checklist/checklist_data.dart';
import '../reports/report_data.dart';
import '../reports/report_form_parts.dart';
import 'mock_checkpoints.dart';
import 'patrol_controller.dart';
import 'patrol_data.dart';
import 'patrol_store.dart';

// דף הסיור (S-20), הסיכום בסוף (FR-43.11), והפס "סיור פעיל" (FR-43.6).

/// "התחלת סיור" מהצ'ק ליסט או מלשונית הדיווח: מתחיל ופותח את דף הסיור, או
/// מציג למה אי אפשר.
Future<void> startPatrol(
  BuildContext context,
  WidgetRef ref,
  Profile profile, {
  String? itemId,
}) async {
  final problem = await ref
      .read(patrolControllerProvider.notifier)
      .start(profile, itemId: itemId);
  if (!context.mounted) return;
  if (problem != null) {
    toast(problem);
    return;
  }
  await openPatrol(context);
}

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
  Future<void> _scan() async {
    // הסריקה במצלמה נוספת בשלב T1.3. עד אז, בגרסת פיתוח, בוחרים מה "נסרק".
    if (!kDebugMode) {
      toast('הסריקה במצלמה עוד לא זמינה.');
      return;
    }
    final code = await showAppSheet<String>(context, (_) => const _FakeScan());
    if (code == null || !mounted) return;
    await scanCode(ref, code);
  }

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
                spacing: 8,
                children: [
                  PrimaryButton(
                    key: const Key('patrol-scan'),
                    text: 'סריקת נקודה',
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

/// סריקה: רטט והודעה (FR-44.6), או השגיאה (FR-44.7).
Future<void> scanCode(WidgetRef ref, String code) async {
  final outcome = await ref.read(patrolControllerProvider.notifier).scan(code);
  switch (outcome) {
    case ScanOk(:final checkpoint):
      unawaited(HapticFeedback.mediumImpact());
      final s = ref.read(patrolControllerProvider)?.scanOf(checkpoint.id);
      toast(
        '${checkpoint.name} נסרק'
        '${s == null ? '' : ' · ${fmtTime(s.time)}'}',
      );
    case ScanError(:final message):
      toast(message);
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title});

  final Widget title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(
        spacing: 8,
        children: [
          Expanded(child: title),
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

/// בגרסת פיתוח: במקום מצלמה, בוחרים איזה קוד "נסרק". כולל קוד שלא של האתר,
/// כדי לראות את ההודעה.
class _FakeScan extends ConsumerWidget {
  const _FakeScan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            'סריקה מדומה (פיתוח)',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: t.ink,
            ),
          ),
          for (final e in mockCheckpointCodes.entries)
            SecondaryButton(
              key: Key('fake-scan-${e.key}'),
              text: e.key,
              onPressed: () => Navigator.of(context).pop(e.value),
            ),
          SecondaryButton(
            key: const Key('fake-scan-unknown'),
            text: 'קוד שלא של האתר',
            onPressed: () =>
                Navigator.of(context).pop('NG1:NotOurSite000000000'),
          ),
        ],
      ),
    );
  }
}

/// הסיכום של "סיום סיור" (FR-43.11, FR-43.18).
class PatrolSummary extends ConsumerStatefulWidget {
  const PatrolSummary({super.key});

  @override
  ConsumerState<PatrolSummary> createState() => _PatrolSummaryState();
}

class _PatrolSummaryState extends ConsumerState<PatrolSummary> {
  final _note = TextEditingController();
  bool _busy = false;
  bool _confirmCancel = false;
  String _err = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _toShell() {
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      final r = await ref
          .read(patrolControllerProvider.notifier)
          .finish(note: _note.text);
      toast(switch (r.result) {
        SendResult.queued => 'אין קליטה. הסיור נשמר בטלפון ויישלח כשתחזור',
        SendResult.sent => 'הסיור נרשם',
      });
      _toShell();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = 'לא הצלחנו לשמור את הסיור. נסו שוב.';
        });
      }
    }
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
                    const FormLabel('הערה (רשות)'),
                    NoteField(
                      controller: _note,
                      fieldKey: const Key('summary-note'),
                      hint: 'משהו שכדאי לדעת?',
                      onChanged: (_) {},
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _err,
                      key: const Key('summary-error'),
                      style: const TextStyle(color: AppTokens.danger),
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
                    key: const Key('summary-save'),
                    text: _busy ? 'שומר…' : 'שמירת הסיור',
                    onPressed: p.complete && !_busy ? _save : null,
                  ),
                  SecondaryButton(
                    key: const Key('summary-back'),
                    text: 'חזרה לסיור',
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).maybePop(),
                  ),
                  SecondaryButton(
                    key: const Key('summary-cancel'),
                    text: _confirmCancel
                        ? 'לחצו שוב כדי לבטל את הסיור'
                        : 'ביטול הסיור',
                    danger: true,
                    onPressed: _busy ? null : _cancel,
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
