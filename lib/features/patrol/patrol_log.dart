import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../data/profile.dart';
import '../reports/models.dart';
import 'patrol_controller.dart';
import 'patrol_data.dart';

// הסיור ביומן, בלי מסלול (FR-43.12 – FR-43.14, S-22, T1.4): בכרטיס של דיווח
// הסיור השעות, המשך, מספר הנקודות והסריקות, ובשורה התגית "6 נקודות". רק
// לקב"ט ולשומר שסייר: לאחר ה-Rules לא נותנים לקרוא את הסיור.

/// החלק של הסיור בכרטיס. דיווח בלי `patrolId` (לפני הסיור המתועד): כלום.
class PatrolCardSection extends ConsumerWidget {
  const PatrolCardSection({
    super.key,
    required this.report,
    required this.profile,
  });

  final Report report;
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = report.patrolId;
    if (id == null) return const SizedBox.shrink();
    if (!canSeePatrol(report, profile)) {
      return _Line(scansHidden, key: const Key('patrol-scans-hidden'));
    }
    return switch (ref.watch(patrolProvider(id))) {
      AsyncValue(:final value?) => _Details(
        start: value.clientStart,
        end: value.clientEnd ?? report.time,
        scans: [for (final s in value.scans) (name: s.name, time: s.time)],
      ),
      AsyncValue(isLoading: true) => _Line(
        scansLoading,
        key: const Key('patrol-scans-loading'),
      ),
      // שגיאה, או סיור שלא נמצא.
      _ => Semantics(
        button: true,
        child: Tappable(
          key: const Key('patrol-scans-retry'),
          onTap: () => ref.invalidate(patrolProvider(id)),
          child: _Line(scansFailed),
        ),
      ),
    };
  }
}

/// התגית "6 נקודות" בשורה ביומן (FR-43.14). עד שהסיור נטען, ולשומר אחר: כלום.
class PatrolPointsTag extends ConsumerWidget {
  const PatrolPointsTag({
    super.key,
    required this.report,
    required this.profile,
  });

  final Report report;
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = report.patrolId;
    if (id == null || !canSeePatrol(report, profile)) {
      return const SizedBox.shrink();
    }
    final p = ref.watch(patrolProvider(id)).value;
    if (p == null) return const SizedBox.shrink();
    return AppTag(
      pointsText(p.scans.length),
      key: Key('patrol-points-${report.id}'),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(
        text,
        style: TextStyle(fontSize: 14, color: context.tokens.muted),
      ),
    );
  }
}

/// "שעות", "משך", "נסרקו", ואחריהם הסריקות לפי הסדר.
class _Details extends StatelessWidget {
  const _Details({required this.start, required this.end, required this.scans});

  final DateTime start;
  final DateTime end;
  final List<({String name, DateTime time})> scans;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    TableRow fact(String k, String v, String key) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 16, bottom: 8),
          child: Text(k, style: TextStyle(fontSize: 14, color: t.muted)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            v,
            key: Key(key),
            style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        key: const Key('patrol-details'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Table(
            columnWidths: const {
              0: IntrinsicColumnWidth(),
              1: FlexColumnWidth(),
            },
            children: [
              fact(
                'שעות',
                ltr('${fmtTime(start)}–${fmtTime(end)}'),
                'patrol-hours',
              ),
              fact(
                'משך',
                patrolDurationText(end.difference(start)),
                'patrol-duration',
              ),
              fact('נסרקו', pointsText(scans.length), 'patrol-points'),
            ],
          ),
          if (scans.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                'הסריקות',
                style: TextStyle(fontWeight: FontWeight.w700, color: t.ink),
              ),
            ),
            for (final (i, s) in scans.indexed)
              Padding(
                key: Key('patrol-scan-$i'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  spacing: 8,
                  children: [
                    Text(
                      '✓',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTokens.ok,
                      ),
                    ),
                    Expanded(
                      child: Text(s.name, style: TextStyle(color: t.ink)),
                    ),
                    Text(
                      fmtTime(s.time),
                      style: TextStyle(
                        color: t.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
