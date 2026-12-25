import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/pin.dart';
import '../../data/profile.dart';
import '../checklist/shift.dart';
import '../map/sub_chips.dart';
import '../patrol/patrol_log.dart';
import '../reports/models.dart';
import '../reports/report_data.dart';
import 'log_data.dart';
import 'log_search.dart';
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
  // החיפוש והמסננים החדשים (PRD-log-search). נשמרים כל עוד הלשונית קיימת.
  final _search = TextEditingController();
  bool _photos = false;
  bool _edited = false;
  // כותרות הקבוצות בזמן חיפוש, לגלילה מהלוח (FR-50.8).
  final _groupKeys = <String, GlobalKey>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearFilters() => setState(() {
    _type = null;
    _guard = null;
    _photos = false;
    _edited = false;
  });

  void _clearAll() {
    _search.clear();
    _clearFilters();
  }

  void _tapNight(String k, LogModel m) {
    setState(() => _night = k);
    if (!m.searching || (m.counts[k] ?? 0) == 0) return;
    final target = _groupKeys[k]?.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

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
      query: _search.text,
      withPhotos: _photos,
      editedOnly: _edited,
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
                const SizedBox(height: 14),
                _SearchField(
                  controller: _search,
                  onChanged: () => setState(() {}),
                ),
                const SizedBox(height: 14),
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
                            selected: !m.searching && k == _night,
                            searching: m.searching,
                            tonight: k == tonight,
                            future: k.compareTo(tonight) > 0,
                            onTap: () => _tapNight(k, m),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6 + 18),
                // `.day`. בזמן חיפוש: כמה תוצאות בשבוע (FR-50.7), ומוכרז.
                Semantics(
                  liveRegion: m.searching,
                  child: Text(
                    m.searching
                        ? '${loaded ? resultsLabel(m.resultCount) : 'מחפש'}'
                              ' בשבוע ${ltr('$first–$last')}'
                        : '${_night == tonight ? 'הלילה' : 'לילה ${label.day}'}, '
                              '${ltr(shiftDates(_night))}'
                              '${loaded ? ' · ${countLabel(m.nightCount)}' : ''}',
                    key: const Key('log-day'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: t.muted,
                    ),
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
          const SizedBox(height: 10),
          // "יש תמונות" ו"נערך" (FR-50.12).
          Semantics(
            label: 'סינון נוסף',
            child: ChipRow(
              inset: 16,
              children: [
                AppChip(
                  key: const Key('flag-photos'),
                  text: 'יש תמונות',
                  selected: _photos,
                  onPressed: () => setState(() => _photos = !_photos),
                ),
                AppChip(
                  key: const Key('flag-edited'),
                  text: 'נערך',
                  selected: _edited,
                  onPressed: () => setState(() => _edited = !_edited),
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
                  _Empty(
                    m.empty,
                    clear: m.clear,
                    hint: m.hint,
                    onClear: m.searching ? _clearAll : _clearFilters,
                  ),
                if (m.searching)
                  for (final g in m.groups) ...[
                    Padding(
                      key: _groupKeys.putIfAbsent(g.night, GlobalKey.new),
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Text(
                        '${g.night == tonight ? 'הלילה' : 'לילה ${nightLabel(g.night).day}'}, '
                        '${ltr(shiftDates(g.night))} · ${g.entries.length}',
                        key: Key('group-${g.night}'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: t.muted,
                        ),
                      ),
                    ),
                    for (final e in g.entries)
                      _LogEntryTile(
                        entry: e,
                        profile: widget.profile,
                        terms: m.terms,
                        onTap: () => _open(e),
                      ),
                  ]
                else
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
    this.searching = false,
  });

  final String night;
  final int count;
  final bool selected;

  /// בזמן חיפוש [count] הוא מספר ההתאמות, ולילה עם התאמות מודגש (FR-50.8).
  final bool searching;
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
      label:
          'לילה ${shiftDates(night)}, '
          '${searching ? resultsLabel(count) : countLabel(count)}',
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
                color: selected || (searching && count > 0)
                    ? t.ink
                    : tonight
                    ? AppTokens.signal
                    : t.line,
                width: searching && count > 0 ? 2 : 1,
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
                      color: searching && count > 0 ? fg : soft,
                      fontWeight: searching && count > 0
                          ? FontWeight.w700
                          : null,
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
    this.terms = const [],
  });

  final LogEntry entry;
  final Profile profile;
  final VoidCallback onTap;

  /// מילות החיפוש: ההערה מוצגת מההתאמה הראשונה, והמילים מודגשות (FR-50.10).
  final List<String> terms;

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
                          child: _NoteLine(note: r.note, terms: terms),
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
  const _Empty(this.text, {this.clear = '', this.hint = '', this.onClear});

  final String text;

  /// הכפתור מתחת להודעה (FR-50.16, FR-50.17), או `''`.
  final String clear;
  final String hint;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final muted = context.tokens.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: Column(
        spacing: 14,
        children: [
          Text(
            text,
            key: const Key('log-empty'),
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
          if (clear.isNotEmpty)
            GhostButton(
              key: const Key('log-clear'),
              onPressed: onClear,
              child: Text(clear),
            ),
          if (hint.isNotEmpty)
            Text(
              hint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: muted),
            ),
        ],
      ),
    );
  }
}

/// שורת ההערה ביומן. בזמן חיפוש: הקטע שבו ההתאמה, והמילים מודגשות. ההדגשה
/// היא חלק מאותו טקסט, בלי תווי כיוון, כדי שהסדר לא ישתנה (סעיף 8).
class _NoteLine extends StatelessWidget {
  const _NoteLine({required this.note, required this.terms});

  final String note;
  final List<String> terms;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = TextStyle(fontSize: 14, color: t.muted);
    final snippet = terms.isEmpty ? null : noteSnippet(note, terms);
    if (snippet == null) {
      return Text(
        note,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final bold = TextStyle(fontWeight: FontWeight.w700, color: t.ink);
    final spans = <TextSpan>[];
    var at = 0;
    for (final m in snippet.ranges) {
      if (m.start > at) {
        spans.add(TextSpan(text: snippet.text.substring(at, m.start)));
      }
      spans.add(
        TextSpan(text: snippet.text.substring(m.start, m.end), style: bold),
      );
      at = m.end;
    }
    if (at < snippet.text.length) {
      spans.add(TextSpan(text: snippet.text.substring(at)));
    }
    return Text.rich(
      TextSpan(style: style, children: spans),
      key: const Key('note-match'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// כיוון השדה לפי התו החזק הראשון: עברית מימין, אנגלית משמאל (סעיף 8).
TextDirection searchDirection(String s) {
  for (final c in s.runes) {
    if (c >= 0x0590 && c <= 0x05FF) return TextDirection.rtl;
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.rtl;
}

/// שדה החיפוש (FR-50.1, FR-50.2, FR-50.19).
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  static const _searchIcon =
      '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.8-3.8"/>';
  static const _clearIcon = '<path d="M6 6l12 12M18 6L6 18"/>';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasText = controller.text.isNotEmpty;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: t.line),
    );
    return Semantics(
      label: 'חיפוש ביומן',
      textField: true,
      child: TextField(
        key: const Key('log-search'),
        controller: controller,
        maxLength: searchMaxLength,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        onChanged: (_) => onChanged(),
        autocorrect: false,
        textInputAction: TextInputAction.search,
        textDirection: searchDirection(controller.text),
        style: TextStyle(color: t.ink),
        decoration: InputDecoration(
          hintText: 'חיפוש בדיווחי השבוע',
          hintTextDirection: TextDirection.rtl,
          hintStyle: TextStyle(color: t.muted),
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: t.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          prefixIcon: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 8),
            child: LineIcon(_searchIcon, size: 20, color: t.muted),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
          suffixIcon: hasText
              ? Semantics(
                  button: true,
                  label: 'ניקוי החיפוש',
                  excludeSemantics: true,
                  child: Tappable.circle(
                    key: const Key('log-search-clear'),
                    onTap: () {
                      controller.clear();
                      onChanged();
                    },
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: LineIcon(_clearIcon, size: 18, color: t.muted),
                      ),
                    ),
                  ),
                )
              : null,
          enabledBorder: border,
          border: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppTokens.signal, width: 3),
          ),
        ),
      ),
    );
  }
}
