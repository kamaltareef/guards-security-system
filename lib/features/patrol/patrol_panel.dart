import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../data/profile.dart';
import '../checklist/checklist_data.dart';
import '../checklist/shift.dart';
import '../log/log_data.dart';
import '../reports/models.dart';
import '../reports/outbox.dart';
import '../reports/report_data.dart';
import 'patrol_controller.dart';
import 'patrol_data.dart';
import 'patrol_view.dart';

// "סיור" בלשונית הדיווח (S-24, FR-43.16): במקום שדות הטופס, הכניסה לדף הסיור.
// אין מכאן שליחה של דיווח סיור.

/// הדיווחים של סיורים מתועדים של [uid] בלילה [shift].
List<Report> myPatrolReports(WidgetRef ref, String shift, String uid) {
  final week = ref.watch(weekReportsProvider(weekStart(shift))).value;
  return [
    for (final r in week ?? const <Report>[])
      if (r.shift == shift &&
          r.type == ReportType.patrol &&
          r.guardUid == uid &&
          r.patrolId != null)
        r,
  ];
}

class PatrolPanel extends ConsumerWidget {
  const PatrolPanel({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final active = ref.watch(patrolControllerProvider);
    final tonight = shiftKey(ref.read(clockProvider)());
    final next = patrolItemToMark(
      ref.watch(templateProvider).value,
      ref.watch(checksProvider(tonight)).value,
      pendingItemIds(
        ref.watch(outboxEntriesProvider).value ?? const [],
        tonight,
        guardUid: profile.uid,
      ),
    );
    final mine = myPatrolReports(ref, tonight, profile.uid);
    return Column(
      key: const Key('patrol-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text(
                'סיור מתועד',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: t.ink,
                ),
              ),
              Text(
                'המסלול ונקודות הביקורת שנסרקו נרשמים בדף הסיור, והדיווח נשלח '
                'בסיום הסיור.',
                style: TextStyle(color: t.muted),
              ),
              PrimaryButton(
                key: const Key('panel-start'),
                text: active == null ? 'התחלת סיור' : 'סיור פעיל · להמשך',
                onPressed: () => active == null
                    ? startPatrol(context, ref, profile)
                    : openPatrol(context),
              ),
              if (next != null && active == null)
                Text(
                  'משימת הסיור הבאה: ${next.time}',
                  key: const Key('panel-next'),
                  style: TextStyle(color: t.muted),
                ),
            ],
          ),
        ),
        if (mine.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'הסיורים שלך הלילה',
            style: TextStyle(fontWeight: FontWeight.w700, color: t.ink),
          ),
          const SizedBox(height: 8),
          for (final r in mine) _MyPatrolRow(report: r),
        ],
        const SizedBox(height: 14),
        Text(
          'סיור נרשם רק אחרי שכל נקודות הביקורת נסרקו.',
          style: TextStyle(fontSize: 14, color: t.muted),
        ),
      ],
    );
  }
}

/// "6 מתוך 6 נקודות · 22:04–22:41".
class _MyPatrolRow extends ConsumerWidget {
  const _MyPatrolRow({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final p = ref.watch(patrolProvider(report.patrolId!)).value;
    final end = p?.clientEnd ?? report.time;
    return Container(
      key: Key('my-patrol-${report.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              p == null ? 'סיור מתועד' : patrolCountText(p),
              style: TextStyle(color: t.ink),
            ),
          ),
          if (p != null)
            Text(
              ltr('${fmtTime(p.clientStart)}–${fmtTime(end)}'),
              style: TextStyle(color: t.muted),
            ),
          if (report.pending) ...[
            const SizedBox(width: 8),
            const AppTag('ממתין לשליחה'),
          ],
        ],
      ),
    );
  }
}

/// התגית של משימת סיור שבוצעה (FR-43.1): "סיור מתועד · X/Y". שומר אחר לא
/// קורא את הסיור, ומקבל רק "סיור מתועד".
class PatrolDoneTag extends ConsumerWidget {
  const PatrolDoneTag({super.key, required this.reportId, required this.shift});

  final String reportId;
  final String shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekReportsProvider(weekStart(shift))).value;
    if (week == null) return const SizedBox.shrink();
    String? patrolId;
    for (final r in week) {
      if (r.id == reportId) patrolId = r.patrolId;
    }
    // סיור שנרשם לפני שהיה סיור מתועד.
    if (patrolId == null) return const AppTag('דרך דיווח');
    final p = ref.watch(patrolProvider(patrolId)).value;
    return AppTag(p == null ? 'סיור מתועד' : patrolCountTag(p));
  }
}
