import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/pin.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../map/sub_chips.dart';
import '../patrol/barcodes_card.dart';
import '../patrol/patrol_controller.dart';
import '../patrol/patrol_data.dart';
import '../patrol/patrol_panel.dart';
import '../patrol/patrol_view.dart';
import '../reports/models.dart';
import '../reports/outbox.dart';
import '../reports/report_data.dart';
import 'checklist_data.dart';
import 'models.dart';
import 'shift.dart';
import 'template_editor.dart';

// `ChecklistView.tsx` (סעיף 5.8 במפרט).

const _doneColor = Color(0xFF23915A);
const _plainColor = Color(0xFF8A97A3);

class ChecklistView extends ConsumerStatefulWidget {
  const ChecklistView({
    super.key,
    required this.profile,
    required this.onReport,
  });

  final Profile profile;

  /// "לדיווח עם תמונות": פותח את טופס הדיווח על הסוג.
  final ValueChanged<ReportType> onReport;

  @override
  ConsumerState<ChecklistView> createState() => _ChecklistViewState();
}

class _ChecklistViewState extends ConsumerState<ChecklistView> {
  /// הלילה שהקב"ט בחר, או `null` כדי לעקוב אחרי הלילה הנוכחי. כך מעבר של
  /// 12:00 כשהמסך פתוח מעביר ללילה החדש (פער 27).
  String? _chosen;
  String? _busyId;
  late String _tonight = _now();
  Timer? _timer;

  String _now() => shiftKey(ref.read(clockProvider)());

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(nightCheckInterval, (_) {
      final now = _now();
      if (now != _tonight) setState(() => _tonight = now);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _act(ChecklistItem item, String shift) async {
    final link = item.link;
    if (link == ReportType.close || link == ReportType.open) {
      widget.onReport(link!);
      return;
    }
    // סיור רק מתועד (FR-43.1): "התחלת סיור", או חזרה לסיור הפעיל.
    if (link == ReportType.patrol) {
      setState(() => _busyId = item.id);
      final active = ref.read(patrolControllerProvider);
      if (active != null) {
        await openPatrol(context);
      } else {
        await startPatrol(context, ref, widget.profile, itemId: item.id);
      }
      if (mounted) setState(() => _busyId = null);
      return;
    }
    setState(() => _busyId = item.id);
    try {
      final result = await markDone(
        checklist: ref.read(checklistRepositoryProvider),
        network: ref.read(networkProvider),
        profile: widget.profile,
        shift: shift,
        item: item,
      );
      toast(switch (result) {
        SendResult.queued => 'אין קליטה. הסימון יישלח כשתחזור',
        _ => 'סומן כבוצע',
      });
    } catch (_) {
      toast('הסימון נכשל. נסו שוב.');
    }
    if (mounted) setState(() => _busyId = null);
  }

  void _edit(ChecklistTemplate template) => showAppSheet<void>(
    context,
    (_) => TemplateEditor(profile: widget.profile, items: template.items),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final officer = widget.profile.isOfficer;
    final tonight = _tonight;
    final shift = _chosen ?? tonight;
    final isCurrent = shift == tonight;
    final template = ref.watch(templateProvider).value;
    final checks = ref.watch(checksProvider(shift)).value;
    final outbox = ref.watch(outboxEntriesProvider).value ?? const [];
    final loaded = template != null && checks != null;
    final model = loaded
        ? buildChecklist(
            template: template,
            checks: checks,
            pending: pendingItemIds(
              outbox,
              shift,
              guardUid: widget.profile.uid,
            ),
            isCurrent: isCurrent,
          )
        : null;

    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: child,
    );

    // בטעינה רק הרשימה מתחלפת ב"טוען…"; הכותרת וכפתורי הלילה נשארים (פער 26).
    return SingleChildScrollView(
      key: const Key('checklist-view'),
      padding: const EdgeInsets.only(top: 16, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pad(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                // `.head-row`
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Text(
                        "צ'ק ליסט משמרת",
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: t.ink,
                        ),
                      ),
                    ),
                    if (officer && template != null)
                      GhostButton(
                        key: const Key('edit-template'),
                        onPressed: () => _edit(template),
                        child: const Text('עריכת רשימה'),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'לילה ${ltr(shiftDates(shift))}, ${ltr(shiftHours)}.'
                  '${model == null ? '' : ' בוצעו ${model.doneCount} מתוך ${model.rows.length}.'}',
                  key: const Key('checklist-lead'),
                  style: TextStyle(fontSize: 15, color: t.muted),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
          if (officer) ...[
            Semantics(
              label: 'בחירת לילה',
              child: ChipRow(
                inset: 16,
                children: [
                  AppChip(
                    key: const Key('night-prev'),
                    text: 'הלילה הקודם',
                    selected: false,
                    onPressed: () =>
                        setState(() => _chosen = addNights(shift, -1)),
                  ),
                  AppChip(
                    key: const Key('night-tonight'),
                    text: 'הלילה',
                    selected: isCurrent,
                    onPressed: () => setState(() => _chosen = null),
                  ),
                  AppChip(
                    key: const Key('night-next'),
                    text: 'הלילה הבא',
                    selected: false,
                    onPressed: isCurrent
                        ? null
                        : () => setState(() {
                            final next = addNights(shift, 1);
                            _chosen = next == tonight ? null : next;
                          }),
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
                if (model == null)
                  const _Empty('טוען…')
                else ...[
                  if (model.rows.isEmpty) const _Empty('אין משימות ברשימה.'),
                  for (final row in model.rows)
                    _TaskTile(
                      row: row,
                      shift: shift,
                      busy: _busyId == row.item.id,
                      onAct: () => _act(row.item, shift),
                    ),
                  for (final c in model.orphans) _OrphanTile(check: c),
                ],
                // ברקודי הסיור (S-26): לקב"ט בלבד.
                if (officer) ...[
                  const SizedBox(height: 18),
                  BarcodesCard(profile: widget.profile),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.entry` של משימה.
class _TaskTile extends ConsumerWidget {
  const _TaskTile({
    required this.row,
    required this.shift,
    required this.busy,
    required this.onAct,
  });

  final ChecklistRow row;
  final String shift;
  final bool busy;
  final VoidCallback onAct;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = row.item;
    final c = row.done;
    final type = item.link;
    final patrol = type == ReportType.patrol;
    // סיור פעיל (FR-43.1): במשימה שממנה התחיל "להמשך", בשאר כבוי.
    final active = patrol ? ref.watch(patrolControllerProvider) : null;
    final mine = active != null && active.itemId == item.id;
    final blocked = active != null && !mine;
    return _Tile(
      key: Key('task-${item.id}'),
      pin: c != null
          ? const AppPin.entry(color: _doneColor, icon: 'check')
          : AppPin.entry(
              color: type?.color ?? _plainColor,
              icon: type?.icon ?? 'task',
            ),
      title: item.title,
      time: item.time,
      line: c != null
          ? '${c.guardName}, ${fmtTime(c.time)}'
          : row.autoHint
          ? 'מסתמן אוטומטית כשנשלח הדיווח.'
          : row.canAct && blocked
          ? hasActivePatrol
          : null,
      tags: [
        if (c != null) const AppTag('בוצע', kind: TagKind.ok),
        if (c?.reportId case final id? when patrol)
          PatrolDoneTag(reportId: id, shift: shift)
        else if (c?.reportId != null)
          const AppTag('דרך דיווח'),
        if (c?.pending == true || row.waiting) const AppTag('ממתין לשליחה'),
        if (row.missed) const AppTag('לא בוצע', kind: TagKind.off),
      ],
      action: row.canAct
          ? GhostButton(
              key: Key('act-${item.id}'),
              onPressed: busy || blocked ? null : onAct,
              child: Text(mine ? 'סיור פעיל · להמשך' : actionLabel(item)),
            )
          : null,
    );
  }
}

/// סימון של משימה שהוסרה מהרשימה.
class _OrphanTile extends StatelessWidget {
  const _OrphanTile({required this.check});

  final Check check;

  @override
  Widget build(BuildContext context) {
    return _Tile(
      key: Key('orphan-${check.id}'),
      pin: const AppPin.entry(color: _doneColor, icon: 'check'),
      title: check.title,
      time: '',
      line: '${check.guardName}, ${fmtTime(check.time)}',
      tags: [
        const AppTag('בוצע', kind: TagKind.ok),
        const AppTag('הוסרה מהרשימה'),
        if (check.pending) const AppTag('ממתין לשליחה'),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.pin,
    required this.title,
    required this.time,
    required this.line,
    required this.tags,
    this.action,
  });

  final Widget pin;
  final String title;
  final String time;
  final String? line;
  final List<Widget> tags;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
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
          pin,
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
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: t.ink,
                        ),
                      ),
                    ),
                    if (time.isNotEmpty)
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 14,
                          color: t.muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (line != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      line!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: t.muted),
                    ),
                  ),
                // `.tags` תמיד תופס את הרווח שלו, גם ריק.
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: tags),
                ),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: action,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: Text(
        text,
        key: const Key('checklist-empty'),
        textAlign: TextAlign.center,
        style: TextStyle(color: context.tokens.muted),
      ),
    );
  }
}
