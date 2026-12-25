import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/pin.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../checklist/checklist_data.dart';
import '../checklist/models.dart';
import '../checklist/shift.dart';
import '../patrol/patrol_panel.dart';
import 'models.dart';
import 'outbox.dart';
import 'report_data.dart';
import 'report_form_parts.dart';

// `ReportView.tsx` (סעיף 5.6 במפרט): טופס אחד. השומר בוחר סוג, והשדות משתנים
// לפי הסוג.

class ReportView extends ConsumerStatefulWidget {
  const ReportView({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends ConsumerState<ReportView> {
  Draft _draft = const Draft();
  String _err = '';
  bool _busy = false;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _chooseType(ReportType type) => setState(() {
    _err = '';
    _draft = _draft.withType(type);
  });

  Future<void> _addPhotos() => pickPhotos(
    context,
    ref,
    room: () => maxPhotos - _draft.photos.length,
    onPhoto: (photo) =>
        setState(() => _draft = _draft.withPhotos([..._draft.photos, photo])),
  );

  void _removePhoto(DraftPhoto photo) => setState(
    () => _draft = _draft.withPhotos([
      for (final p in _draft.photos)
        if (!identical(p, photo)) p,
    ]),
  );

  Future<void> _send() async {
    final problem = validateDraft(_draft);
    if (problem.isNotEmpty) {
      setState(() => _err = problem);
      return;
    }
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      final shift = shiftKey();
      final item = itemForReport(
        ref.read(templateProvider).value,
        ref.read(checksProvider(shift)).value,
        pendingItemIds(
          ref.read(outboxEntriesProvider).value ?? [],
          shift,
          guardUid: widget.profile.uid,
        ),
        _draft.type!,
      );
      final result = await sendReport(
        reports: ref.read(reportsRepositoryProvider),
        outbox: ref.read(outboxProvider),
        network: ref.read(networkProvider),
        profile: widget.profile,
        draft: _draft,
        checkItem: item,
      );
      if (!mounted) return;
      setState(() {
        _draft = const Draft();
        _note.clear();
      });
      toast(switch ((result, item)) {
        (SendResult.queued, _) =>
          'אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור',
        (SendResult.sent, final ChecklistItem i) =>
          'הדיווח נשלח, "${i.title}" סומן בצ\'ק ליסט',
        (SendResult.sent, null) => 'הדיווח נשלח',
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _err = 'לא הצלחנו לשמור את הדיווח. נסו שוב.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    // בקשה מהצ'ק ליסט לפתוח על סוג: רק `withType`, ושגיאה קודמת לא מתנקה
    // (סעיף 12 בהשלמות).
    ref.listen(reportPresetProvider, (_, preset) {
      if (preset != null) {
        setState(() => _draft = _draft.withType(preset.type));
      }
    });
    // מאזינים כבר עכשיו, כדי שבשליחה יהיו נתונים לחישוב המשימה.
    ref.watch(templateProvider);
    ref.watch(checksProvider(shiftKey()));
    ref.watch(outboxEntriesProvider);

    final t = context.tokens;
    final type = _draft.type;
    // הכול בנוי תמיד, כמו `.scroll` ב-Web (בלי בנייה עצלה של ListView).
    return SingleChildScrollView(
      key: const Key('report-view'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          Text(
            'דיווח חדש',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: t.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'השם שלך והשעה נרשמים אוטומטית.',
            style: TextStyle(fontSize: 15, color: t.muted),
          ),
          const SizedBox(height: 18),
          const FormLabel('סוג דיווח'),
          for (var row = 0; row < ReportType.values.length; row += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    for (var i = row; i < row + 2; i++)
                      Expanded(
                        child: i < ReportType.values.length
                            ? _TypeButton(
                                type: ReportType.values[i],
                                selected: type == ReportType.values[i],
                                onTap: () => _chooseType(ReportType.values[i]),
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          // סיור: רק מתועד, דרך דף הסיור (FR-43.16).
          if (type == ReportType.patrol)
            PatrolPanel(profile: widget.profile)
          else ...[
            if (type != null && type.photos) ...[
              FormLabel(type.noteRequired ? 'תמונות (רשות)' : 'תמונות'),
              PhotoGrid(
                photos: _draft.photos,
                canAdd: _draft.photos.length < maxPhotos,
                onAdd: _addPhotos,
                onRemove: _removePhoto,
              ),
              const SizedBox(height: 18),
            ],
            if (type != null && type.alarm != null) ...[
              AlarmFields(
                type: type,
                alarm: _draft.alarm,
                mode: _draft.alarmMode,
                onAlarm: (v) => setState(() => _draft = _draft.withAlarm(v)),
                onMode: (m) => setState(() => _draft = _draft.withAlarmMode(m)),
              ),
              const SizedBox(height: 18),
            ],
            if (type != null) ...[
              FormLabel(
                type == ReportType.problem
                    ? 'מה הבעיה?'
                    : type.noteRequired
                    ? 'הערה'
                    : 'הערה (רשות)',
              ),
              NoteField(
                controller: _note,
                hint: switch (type) {
                  ReportType.problem =>
                    'מה לא תקין ואיפה? (למשל: שער 2 לא נסגר עד הסוף)',
                  ReportType.incident => 'מה קרה ואיפה?',
                  _ => 'משהו שכדאי לדעת?',
                },
                onChanged: (v) => setState(() => _draft = _draft.withNote(v)),
              ),
              const SizedBox(height: 18 - 8),
              // `.err`: תמיד תופס שורה, כדי שהכפתור לא יקפוץ.
              Semantics(
                liveRegion: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 14 * 1.5),
                  child: Text(
                    _err,
                    key: const Key('report-error'),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppTokens.danger,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              PrimaryButton(
                key: const Key('report-send'),
                text: _busy ? 'שולח…' : 'שליחת דיווח',
                onPressed: _busy ? null : _send,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// `.type-btn`.
class _TypeButton extends StatelessWidget {
  const _TypeButton({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ReportType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      child: Tappable(
        key: Key('type-${type.value}'),
        radius: 12,
        onTap: onTap,
        child: Container(
          // נבחר: מסגרת 1.5 וצל פנימי 1.5. הפיצוי ב-padding שומר על אותו גודל.
          padding: EdgeInsets.all(selected ? 10.5 : 12),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(
              color: selected ? t.ink : t.line,
              width: selected ? 3 : 1.5,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 10,
            children: [
              AppPin.plain(color: type.color, icon: type.icon),
              Expanded(
                child: Text(
                  type.label,
                  style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
