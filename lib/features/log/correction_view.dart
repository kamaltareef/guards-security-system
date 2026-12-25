import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../checklist/checklist_data.dart';
import '../reports/correction_data.dart';
import '../reports/models.dart';
import '../reports/outbox.dart';
import '../reports/report_data.dart';
import '../reports/report_form_parts.dart';
import 'log_data.dart';

// טופס התיקון (S-17, FR-48.4 – FR-48.11): הערכים הנוכחיים, התמונות שנשלחו
// נעולות, וסיבה חובה. נפתח מכרטיס הדיווח ביומן.

class CorrectionForm extends ConsumerStatefulWidget {
  const CorrectionForm({
    super.key,
    required this.report,
    required this.profile,
  });

  /// הדיווח כמו שהוא בשרת כשהטופס נפתח. התיקון נכתב על הגרסה הזאת.
  final Report report;
  final Profile profile;

  @override
  ConsumerState<CorrectionForm> createState() => _CorrectionFormState();
}

class _CorrectionFormState extends ConsumerState<CorrectionForm> {
  late CorrectionDraft _draft = CorrectionDraft.of(widget.report);
  late final _note = TextEditingController(text: widget.report.note);
  final _reason = TextEditingController();
  String _err = '';
  bool _busy = false;

  Report get _r => widget.report;

  @override
  void dispose() {
    _note.dispose();
    _reason.dispose();
    super.dispose();
  }

  int get _room => maxPhotos - _r.photos.length - _draft.newPhotos.length;

  Future<void> _addPhotos() => pickPhotos(
    context,
    ref,
    room: () => _room,
    onPhoto: (photo) => setState(
      () => _draft = _draft.withPhotos([..._draft.newPhotos, photo]),
    ),
  );

  void _removePhoto(DraftPhoto photo) => setState(
    () => _draft = _draft.withPhotos([
      for (final p in _draft.newPhotos)
        if (!identical(p, photo)) p,
    ]),
  );

  Future<void> _save() async {
    // אם הלילה עבר בזמן שהטופס פתוח, נבדק שוב, והטיוטה נשארת (FR-48.3).
    final outbox = ref.read(outboxProvider);
    final access = correctAccess(
      _r,
      widget.profile,
      ref.read(clockProvider)(),
      queued: outbox.hasCorrection(_r.id),
    );
    final problem = access == CorrectAccess.allowed
        ? validateCorrection(_r, _draft)
        : correctHint(access, widget.profile) ?? 'אי אפשר לתקן את הדיווח.';
    if (problem.isNotEmpty) {
      setState(() => _err = problem);
      return;
    }
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      final result = await sendCorrection(
        reports: ref.read(reportsRepositoryProvider),
        outbox: outbox,
        network: ref.read(networkProvider),
        profile: widget.profile,
        server: _r,
        draft: _draft,
      );
      if (!mounted) return;
      switch (result) {
        case CorrectionResult.sent:
          toast('התיקון נשמר');
        case CorrectionResult.queued:
          toast('אין קליטה. התיקון יישמר כשתחזור');
        case CorrectionResult.dropped:
          // ההודעה מגיעה מהתור, דרך המעטפת.
          break;
      }
      Navigator.of(context).pop();
    } on CorrectionConflict {
      if (!mounted) return;
      toast(conflictMessage);
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _err = 'לא הצלחנו לשמור את התיקון. נסו שוב.';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final type = _r.type;
    // "חזרה" או לחיצה בחוץ לא מוחקות תיקון שהתחילו בלי לשאול. גרירה למטה כבויה
    // בחלונית הזאת (showAppSheet), כי היא סוגרת בלי לעבור כאן.
    return PopScope(
      canPop: !_busy && !correctionTouched(_r, _draft),
      onPopInvokedWithResult: (didPop, _) => _confirmClose(didPop),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          key: const Key('correction-form'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'תיקון דיווח',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: t.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${type.label} · ${ltr(fmtTime(_r.time))} · ${_r.guardName}',
              style: TextStyle(fontSize: 14, color: t.muted),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: t.surface2,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'הסוג, השעה והשם לא משתנים.',
                style: TextStyle(fontSize: 14, color: t.muted),
              ),
            ),
            const SizedBox(height: 16),
            if (type.alarm != null) ...[
              AlarmFields(
                type: type,
                alarm: _draft.alarm,
                mode: _draft.alarmMode,
                onAlarm: (v) => setState(() => _draft = _draft.withAlarm(v)),
                onMode: (m) => setState(() => _draft = _draft.withAlarmMode(m)),
              ),
              const SizedBox(height: 16),
            ],
            // בסיור אין תמונות (FR-48.6).
            if (type.photos) ...[
              const FormLabel('תמונות'),
              PhotoGrid(
                locked: [
                  for (final (i, p) in _r.photos.indexed)
                    _LockedThumb(path: p.path, index: i),
                ],
                photos: _draft.newPhotos,
                canAdd: _room > 0,
                onAdd: _addPhotos,
                onRemove: _removePhoto,
              ),
              const SizedBox(height: 16),
            ],
            FormLabel(
              type == ReportType.problem
                  ? 'מה הבעיה?'
                  : type.noteRequired
                  ? 'הערה'
                  : 'הערה (רשות)',
            ),
            NoteField(
              controller: _note,
              hint: 'משהו שכדאי לדעת?',
              onChanged: (v) => setState(() => _draft = _draft.withNote(v)),
            ),
            const SizedBox(height: 16),
            const FormLabel('למה מתקנים?'),
            NoteField(
              fieldKey: const Key('correction-reason'),
              controller: _reason,
              hint: 'למשל: סימנתי סוג דריכה לא נכון',
              maxLength: maxReasonLength,
              onChanged: (v) => setState(() => _draft = _draft.withReason(v)),
            ),
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 14 * 1.5),
                child: Text(
                  _err,
                  key: const Key('correction-error'),
                  style: const TextStyle(fontSize: 14, color: AppTokens.danger),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              key: const Key('correction-save'),
              text: _busy ? 'שומר…' : 'שמירת התיקון',
              onPressed: _busy ? null : _save,
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              key: const Key('correction-cancel'),
              text: 'ביטול',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClose(bool didPop) async {
    if (didPop || _busy) return;
    final ok = await showConfirmDialog(
      context,
      text: 'לסגור בלי לשמור? מה שכתבת בתיקון יימחק.',
      confirm: 'סגירה',
      cancel: 'המשך עריכה',
      danger: true,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }
}

/// תמונה שכבר נשלחה, מהשרת. בכישלון: ריבוע ריק.
class _LockedThumb extends ConsumerWidget {
  const _LockedThumb({required this.path, required this.index});

  final String path;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(reportPhotoProvider(path)).value;
    if (bytes == null) return const SizedBox.shrink();
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      cacheWidth: 300,
      gaplessPlayback: true,
      semanticLabel: 'תמונה ${index + 1}',
    );
  }
}
