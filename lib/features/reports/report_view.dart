import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/pin.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../checklist/checklist_data.dart';
import '../checklist/models.dart';
import '../checklist/shift.dart';
import 'models.dart';
import 'outbox.dart';
import 'photos.dart';
import 'report_data.dart';

// `ReportView.tsx` (סעיף 5.6 במפרט): טופס אחד. השומר בוחר סוג, והשדות משתנים
// לפי הסוג.

enum _PhotoFrom { camera, gallery }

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

  Future<void> _addPhotos() async {
    final from = await showAppSheet<_PhotoFrom>(
      context,
      (context) => const _PhotoSourceSheet(),
    );
    if (from == null || !mounted) return;
    final source = ref.read(photoSourceProvider);
    final compress = ref.read(compressPhotoProvider);
    final room = maxPhotos - _draft.photos.length;
    List<Uint8List> files;
    try {
      files = switch (from) {
        _PhotoFrom.camera => [?await source.camera()],
        _PhotoFrom.gallery => await source.gallery(room),
      };
    } catch (_) {
      toast('לא הצלחנו לטעון את התמונה');
      return;
    }
    if (files.length > room) {
      files = files.sublist(0, room);
      toast('אפשר לצרף עד $maxPhotos תמונות');
    }
    // אחת אחת, וכל כישלון מקבל הודעה משלו (פער 25).
    for (final f in files) {
      try {
        final photo = await compress(f);
        if (!mounted) return;
        if (_draft.photos.length >= maxPhotos) return;
        setState(() => _draft = _draft.withPhotos([..._draft.photos, photo]));
      } catch (_) {
        toast('לא הצלחנו לטעון את התמונה');
      }
    }
  }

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
        pendingItemIds(ref.read(outboxEntriesProvider).value ?? [], shift),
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
          const _Label('סוג דיווח'),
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
          if (type != null && type.photos) ...[
            _Label(type.noteRequired ? 'תמונות (רשות)' : 'תמונות'),
            _PhotoGrid(
              photos: _draft.photos,
              canAdd: _draft.photos.length < maxPhotos,
              onAdd: _addPhotos,
              onRemove: _removePhoto,
            ),
            const SizedBox(height: 18),
          ],
          if (type?.alarm case final alarm?) ...[
            _CheckRow(
              key: const Key('alarm'),
              text: alarm,
              value: _draft.alarm,
              onTap: () =>
                  setState(() => _draft = _draft.withAlarm(!_draft.alarm)),
            ),
            if (type!.alarmModes && _draft.alarm)
              Semantics(
                label: 'סוג הדריכה',
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16, top: 8),
                  child: Column(
                    spacing: 6,
                    children: [
                      for (final m in AlarmMode.values)
                        _CheckRow(
                          key: Key('alarm-${m.value}'),
                          text: m.label,
                          value: _draft.alarmMode == m,
                          radio: true,
                          onTap: () =>
                              setState(() => _draft = _draft.withAlarmMode(m)),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 18),
          ],
          if (type != null) ...[
            _Label(
              type == ReportType.problem
                  ? 'מה הבעיה?'
                  : type.noteRequired
                  ? 'הערה'
                  : 'הערה (רשות)',
            ),
            _NoteField(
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
                  style: const TextStyle(fontSize: 14, color: AppTokens.danger),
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
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: context.tokens.ink,
        ),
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
      child: GestureDetector(
        key: Key('type-${type.value}'),
        behavior: HitTestBehavior.opaque,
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

/// `.photos`: רשת של `minmax(86px, 1fr)` עם רווח 8, ריבועים. בטלפון של 375
/// אלה שלושה טורים.
class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({
    required this.photos,
    required this.canAdd,
    required this.onAdd,
    required this.onRemove,
  });

  final List<DraftPhoto> photos;
  final bool canAdd;
  final VoidCallback onAdd;
  final ValueChanged<DraftPhoto> onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LayoutBuilder(
      builder: (context, c) {
        final columns = ((c.maxWidth + 8) / (86 + 8)).floor().clamp(1, 99);
        final side = (c.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, p) in photos.indexed)
              SizedBox.square(
                dimension: side,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: t.surface2),
                      Image.memory(
                        p.bytes,
                        fit: BoxFit.cover,
                        cacheWidth: 300,
                        semanticLabel: 'תמונה ${i + 1}',
                        gaplessPlayback: true,
                      ),
                      Positioned(
                        top: 4,
                        left: 4,
                        child: Semantics(
                          button: true,
                          label: 'הסרת תמונה',
                          child: GestureDetector(
                            key: Key('remove-photo-$i'),
                            onTap: () => onRemove(p),
                            child: Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: Color(0xA6000000),
                                shape: BoxShape.circle,
                              ),
                              child: const Text(
                                '×',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (canAdd)
              SizedBox.square(
                dimension: side,
                child: Semantics(
                  button: true,
                  child: GestureDetector(
                    key: const Key('add-photo'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onAdd,
                    child: CustomPaint(
                      painter: _DashedBorder(t.line),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 4,
                        children: [
                          LineIcon(ShellIcons.camera, size: 26, color: t.muted),
                          Text(
                            'הוספת תמונה',
                            style: TextStyle(fontSize: 13, color: t.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// "הוספת תמונה": מהמצלמה או מהגלריה. במקור הדפדפן מציג חלון בחירה משלו.
class _PhotoSourceSheet extends StatelessWidget {
  const _PhotoSourceSheet();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget option(_PhotoFrom from, String icon, String text) => Semantics(
      button: true,
      child: GestureDetector(
        key: Key('photo-from-${from.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(from),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 12,
            children: [
              LineIcon(icon, size: 22, color: t.ink),
              Text(
                text,
                style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          'הוספת תמונה',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: t.ink,
          ),
        ),
        const SizedBox(height: 4),
        option(_PhotoFrom.camera, ShellIcons.camera, 'צילום'),
        option(_PhotoFrom.gallery, ShellIcons.gallery, 'בחירה מהגלריה'),
      ],
    );
  }
}

/// `textarea`: לפחות 96 גובה, מסגרת 1, רדיוס 12.
class _NoteField extends StatelessWidget {
  const _NoteField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return TextField(
      key: const Key('report-note'),
      controller: controller,
      onChanged: onChanged,
      minLines: 3,
      maxLines: 6,
      style: TextStyle(color: t.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: t.muted),
        filled: true,
        fillColor: t.surface,
        contentPadding: const EdgeInsets.all(12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: t.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTokens.signal, width: 3),
        ),
      ),
    );
  }
}

/// `.check`: שורה עם תיבת סימון או רדיו של 22×22.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    super.key,
    required this.text,
    required this.value,
    required this.onTap,
    this.radio = false,
  });

  final String text;
  final bool value;
  final VoidCallback onTap;
  final bool radio;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      checked: value,
      inMutuallyExclusiveGroup: radio,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 12,
            children: [
              Container(
                width: 22,
                height: 22,
                padding: EdgeInsets.all(radio ? 4 : 2),
                decoration: BoxDecoration(
                  shape: radio ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: radio ? null : BorderRadius.circular(3),
                  color: !radio && value ? t.ink : null,
                  border: Border.all(
                    color: value ? t.ink : t.muted,
                    width: 1.5,
                  ),
                ),
                child: !value
                    ? null
                    : radio
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: t.ink,
                          shape: BoxShape.circle,
                        ),
                      )
                    : LineIcon(
                        '<path d="M3.5 8.5l3 3 6-7"/>',
                        size: 16,
                        color: t.surface,
                        viewBox: 16,
                        strokeWidth: 2,
                      ),
              ),
              Expanded(
                child: Text(
                  text,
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

class _DashedBorder extends CustomPainter {
  const _DashedBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(10),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => oldDelegate.color != color;
}
