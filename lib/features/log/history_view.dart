import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../reports/correction_data.dart';
import '../reports/models.dart';
import 'log_data.dart';
import 'report_card.dart';

// "היסטוריית שינויים" (S-18, FR-48.14): כל הגרסאות מהחדשה לישנה, ומה השתנה
// בכל אחת לעומת הקודמת. נטען רק כשפותחים (NFR-COR-3).

class ReportHistory extends ConsumerWidget {
  const ReportHistory({super.key, required this.report});

  final Report report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final r = liveReport(ref, report);
    final versions = ref.watch(reportVersionsProvider(r.id));
    return Column(
      key: const Key('report-history'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'היסטוריית שינויים',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: t.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${r.type.label} · ${fmtDate(r.time)}, ${ltr(fmtTime(r.time))}',
          style: TextStyle(fontSize: 14, color: t.muted),
        ),
        const SizedBox(height: 14),
        switch (versions) {
          AsyncValue(:final value?) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final e in history(r, value)) _Version(type: r.type, e: e),
            ],
          ),
          AsyncValue(hasError: true) => Text(
            'לא הצלחנו לטעון את ההיסטוריה.',
            style: TextStyle(color: t.muted),
          ),
          _ => Text('טוען…', style: TextStyle(color: t.muted)),
        },
      ],
    );
  }
}

class _Version extends StatelessWidget {
  const _Version({required this.type, required this.e});

  final ReportType type;
  final HistoryEntry e;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = e.version;
    final original = v.n == 1;
    final muted = TextStyle(fontSize: 14, color: t.muted);
    final ink = TextStyle(fontSize: 14, color: t.ink);
    final summary = contentSummary(type, v.content);
    return Container(
      key: Key('version-${v.n}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: e.current ? t.surface : t.surface2,
        border: Border.all(color: e.current ? t.ink : t.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            [
              'גרסה ${v.n}',
              if (e.current) 'הנוכחית',
              if (original) 'המקור',
            ].join(' · '),
            style: TextStyle(fontWeight: FontWeight.w700, color: t.ink),
          ),
          Text(
            '${v.byName}, ${fmtDate(v.at)} בשעה ${fmtTime(v.at)}',
            style: muted,
          ),
          if (v.reason case final reason?)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('למה: $reason', style: ink),
            ),
          for (final c in e.changes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: c.before == null
                  ? Text(c.label, style: ink)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${c.label}:', style: muted),
                        Text.rich(
                          TextSpan(
                            children: [
                              // כל ערך מבודד (FSI…PDI), כדי שהערה באנגלית לא
                              // תהפוך את הסדר: הישן מימין והחדש משמאל.
                              TextSpan(
                                text: '\u2068${c.before}\u2069',
                                style: TextStyle(
                                  color: t.muted,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              const TextSpan(text: ' ← '),
                              TextSpan(
                                text: '\u2068${c.after}\u2069',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          style: ink,
                        ),
                      ],
                    ),
            ),
          // במקור (ובכל גרסה בלי שינויים מחושבים) מציגים את התוכן עצמו.
          if (original && summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(summary, style: ink),
            ),
        ],
      ),
    );
  }
}
