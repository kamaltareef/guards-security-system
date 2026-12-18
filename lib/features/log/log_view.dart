import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/pin.dart';
import '../../data/profile.dart';
import '../checklist/shift.dart';
import '../map/sub_chips.dart';
import '../patrol/patrol_log.dart';
import '../reports/models.dart';
import '../reports/report_data.dart';
import 'log_data.dart';
import 'report_card.dart';

// `LogView.tsx` (סעיף 5.7 במפרט): יומן אחד משותף לכל השומרים. מדפדפים בלוח
// שבועי, וכל יום בלוח הוא לילה (משמרת).

class LogView extends ConsumerStatefulWidget {
  const LogView({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<LogView> createState() => _LogViewState();
}

class _LogViewState extends ConsumerState<LogView> {
  // הלילה הנבחר נקבע בפתיחה. מעבר של 12:00 לא מזיז אותו (פער 27).
  String _night = shiftKey();
  ReportType? _type;
  String? _guard;

  void _open(LogEntry e) => showAppSheet<void>(
    context,
    (_) => ReportCard(entry: e, profile: widget.profile),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tonight = shiftKey();
    final week = weekStart(_night);
    final reports = ref.watch(weekReportsProvider(week));
    final outbox = ref.watch(outboxEntriesProvider).value ?? const [];
    final m = buildLog(
      sent: reports.value,
      outbox: outbox,
      profile: widget.profile,
      night: _night,
      tonight: tonight,
      typeFilter: _type,
      guardFilter: _guard,
    );
    final loaded = reports.hasValue;
    final label = nightLabel(_night);
    final first = nightLabel(m.nights.first).date;
    final last = nightLabel(m.nights.last).date;

    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: child,
    );

    return SingleChildScrollView(
      key: const Key('log-view'),
      padding: const EdgeInsets.only(top: 16, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pad(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                Text(
                  'יומן משמרת',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: t.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'יומן משותף לכל השומרים. כל יום בלוח הוא לילה אחד.',
                  style: TextStyle(fontSize: 15, color: t.muted),
                ),
                const SizedBox(height: 18),
                // `.week-nav`
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    for (final w in <Widget>[
                      GhostButton(
                        key: const Key('week-prev'),
                        onPressed: () => setState(
                          () => _night = goWeek(_night, -1, tonight),
                        ),
                        child: const Text('השבוע הקודם'),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'שבוע '),
                            TextSpan(text: ltr('$first–$last')),
                          ],
                        ),
                        key: const Key('week-title'),
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: t.ink,
                        ),
                      ),
                      GhostButton(
                        key: const Key('week-next'),
                        onPressed: m.nights.contains(tonight)
                            ? null
                            : () => setState(
                                () => _night = goWeek(_night, 1, tonight),
                              ),
                        child: const Text('השבוע הבא'),
                      ),
                    ])
                      // מתכווץ רק אם אין מקום (בטלפון צר מאוד, או בגופן של הבדיקות).
                      Flexible(
                        child: FittedBox(fit: BoxFit.scaleDown, child: w),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Semantics(
                  label: 'בחירת לילה',
                  child: Row(
                    spacing: 6,
                    children: [
                      for (final k in m.nights)
                        Expanded(
                          child: _NightButton(
                            night: k,
                            count: m.counts[k] ?? 0,
                            selected: k == _night,
                            tonight: k == tonight,
                            future: k.compareTo(tonight) > 0,
                            onTap: () => setState(() => _night = k),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6 + 18),
                // `.day`
                Text(
                  '${_night == tonight ? 'הלילה' : 'לילה ${label.day}'}, '
                  '${ltr(shiftDates(_night))}'
                  '${loaded ? ' · ${countLabel(m.nightCount)}' : ''}',
                  key: const Key('log-day'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: t.muted,
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          // `.chips.filters`: מקצה לקצה, בלי צל.
          Semantics(
            label: 'סינון לפי סוג',
            child: ChipRow(
              inset: 16,
              children: [
                AppChip(
                  key: const Key('type-all'),
                  text: 'הכול',
                  selected: _type == null,
                  onPressed: () => setState(() => _type = null),
                ),
                for (final type in ReportType.values)
                  AppChip(
                    key: Key('type-filter-${type.value}'),
                    text: type.label,
                    dotColor: type.color,
                    selected: _type == type,
                    onPressed: () => setState(() => _type = type),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (m.guards.length > 1) ...[
            Semantics(
              label: 'סינון לפי שומר',
              child: ChipRow(
                inset: 16,
                children: [
                  AppChip(
                    key: const Key('guard-all'),
                    text: 'כל השומרים',
                    selected: m.guardFilter == null,
                    onPressed: () => setState(() => _guard = null),
                  ),
                  for (final g in m.guards)
                    AppChip(
                      key: Key('guard-${g.uid}'),
                      text: g.name,
                      selected: m.guardFilter == g.uid,
                      onPressed: () => setState(() => _guard = g.uid),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          pad(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reports.isLoading && !reports.hasValue)
                  const _Empty('טוען…')
                else if (reports.hasError && !reports.hasValue)
                  const _Empty('לא הצלחנו לטעון את היומן.')
                else if (m.empty.isNotEmpty)
                  _Empty(m.empty),
                for (final e in m.list)
                  _LogEntryTile(
                    entry: e,
                    profile: widget.profile,
                    onTap: () => _open(e),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// כפתור בלוח השבועי: אות היום, תאריך, ומספר דיווחים (`–` ל-0, ריק בעתיד).
class _NightButton extends StatelessWidget {
  const _NightButton({
    required this.night,
    required this.count,
    required this.selected,
    required this.tonight,
    required this.future,
    required this.onTap,
  });

  final String night;
  final int count;
  final bool selected;
  final bool tonight;
  final bool future;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = nightLabel(night);
    final fg = selected ? t.surface : t.ink;
    final soft = selected ? t.surface.withValues(alpha: 0.8) : t.muted;
    const tabular = [FontFeature.tabularFigures()];
    return Semantics(
      button: true,
      selected: selected,
      enabled: !future,
      label: 'לילה ${shiftDates(night)}, ${countLabel(count)}',
      excludeSemantics: true,
      child: Tappable(
        key: Key('night-$night'),
        radius: 12,
        onTap: future ? null : onTap,
        child: Opacity(
          opacity: future ? 0.35 : 1,
          child: Container(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            decoration: BoxDecoration(
              color: selected ? t.ink : t.surface,
              border: Border.all(
                color: selected
                    ? t.ink
                    : tonight
                    ? AppTokens.signal
                    : t.line,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            // בגופן גדול היום והתאריך מתכווצים, ולא נשברים לכמה שורות.
            child: Column(
              spacing: 1,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l.day,
                    style: TextStyle(fontSize: 12, color: soft),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l.date,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: fg,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 18),
                  child: Text(
                    future ? '' : (count == 0 ? '–' : '$count'),
                    style: TextStyle(
                      fontSize: 12,
                      color: soft,
                      fontFeatures: tabular,
                    ),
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

/// `.entry` ביומן: סיכה, סוג ושעה, הערה בשורה אחת, ותגיות.
class _LogEntryTile extends StatelessWidget {
  const _LogEntryTile({
    required this.entry,
    required this.profile,
    required this.onTap,
  });

  final LogEntry entry;
  final Profile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final r = entry.report;
    final mine = r.guardUid == profile.uid;
    final type = r.type;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        child: Tappable(
          key: Key('entry-${r.id}'),
          radius: 12,
          onTap: onTap,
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
                AppPin.entry(color: type.color, icon: type.icon),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          Flexible(
                            child: Text(
                              type.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w500,
                                color: t.ink,
                              ),
                            ),
                          ),
                          Text(
                            fmtTime(r.time),
                            style: TextStyle(
                              fontSize: 14,
                              color: t.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (r.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            r.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: t.muted),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            AppTag(mine ? 'אני' : r.guardName),
                            if (type == ReportType.patrol)
                              PatrolPointsTag(report: r, profile: profile),
                            if (r.photos.isNotEmpty)
                              AppTag(photosLabel(r.photos.length)),
                            if (type.alarm != null && r.alarm == true)
                              AppTag(
                                '${type.alarm}'
                                '${r.alarmMode == null ? '' : ' · ${r.alarmMode!.label}'}',
                                kind: TagKind.ok,
                              ),
                            if (r.edited) const AppTag('נערך'),
                            if (r.pending) const AppTag('ממתין לשליחה'),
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

/// `.empty`.
class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: Text(
        text,
        key: const Key('log-empty'),
        textAlign: TextAlign.center,
        style: TextStyle(color: context.tokens.muted),
      ),
    );
  }
}
