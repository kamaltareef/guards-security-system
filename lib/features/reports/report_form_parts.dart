import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/toast.dart';
import 'models.dart';
import 'photos.dart';

// חלקים של טופס הדיווח (`ReportView.tsx`), שגם טופס התיקון (S-17) משתמש בהם.

enum PhotoFrom { camera, gallery }

/// "הוספת תמונה": שואל מאיפה, דוחס אחת אחת, ומוסיף כל עוד יש מקום. [room]
/// נבדק מחדש לפני כל תמונה, כי הטופס יכול להשתנות בינתיים.
Future<void> pickPhotos(
  BuildContext context,
  WidgetRef ref, {
  required int Function() room,
  required ValueChanged<DraftPhoto> onPhoto,
}) async {
  final from = await showAppSheet<PhotoFrom>(
    context,
    (context) => const PhotoSourceSheet(),
  );
  if (from == null || !context.mounted) return;
  final source = ref.read(photoSourceProvider);
  final compress = ref.read(compressPhotoProvider);
  final free = room();
  List<Uint8List> files;
  try {
    files = switch (from) {
      PhotoFrom.camera => [?await source.camera()],
      PhotoFrom.gallery => await source.gallery(free),
    };
  } catch (_) {
    toast('לא הצלחנו לטעון את התמונה');
    return;
  }
  if (files.length > free) {
    files = files.sublist(0, free);
    toast('אפשר לצרף עד $maxPhotos תמונות');
  }
  // אחת אחת, וכל כישלון מקבל הודעה משלו (פער 25).
  for (final f in files) {
    try {
      final photo = await compress(f);
      if (!context.mounted) return;
      if (room() <= 0) return;
      onPhoto(photo);
    } catch (_) {
      toast('לא הצלחנו לטעון את התמונה');
    }
  }
}

/// "אזעקה נדרכה" / "אזעקה נוטרלה", ובסגירה גם סוג הדריכה.
class AlarmFields extends StatelessWidget {
  const AlarmFields({
    super.key,
    required this.type,
    required this.alarm,
    required this.mode,
    required this.onAlarm,
    required this.onMode,
  });

  final ReportType type;
  final bool alarm;
  final AlarmMode? mode;
  final ValueChanged<bool> onAlarm;
  final ValueChanged<AlarmMode> onMode;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckRow(
          key: const Key('alarm'),
          text: type.alarm!,
          value: alarm,
          onTap: () => onAlarm(!alarm),
        ),
        if (type.alarmModes && alarm)
          Semantics(
            label: 'סוג הדריכה',
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 16, top: 8),
              child: Column(
                spacing: 6,
                children: [
                  for (final m in AlarmMode.values)
                    CheckRow(
                      key: Key('alarm-${m.value}'),
                      text: m.label,
                      value: mode == m,
                      radio: true,
                      onTap: () => onMode(m),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key});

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

/// `.photos`: רשת של `minmax(86px, 1fr)` עם רווח 8, ריבועים. בטלפון של 375
/// אלה שלושה טורים.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({
    super.key,
    required this.photos,
    required this.canAdd,
    required this.onAdd,
    required this.onRemove,
    this.locked = const [],
  });

  /// בתיקון: התמונות שכבר נשלחו, לפני החדשות, עם מנעול ובלי "הסרה"
  /// (FR-48.6).
  final List<Widget> locked;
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
            for (final (i, l) in locked.indexed)
              SizedBox.square(
                key: Key('locked-photo-$i'),
                dimension: side,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: t.surface2),
                      l,
                      Positioned(
                        top: 4,
                        left: 4,
                        child: Semantics(
                          label: 'תמונה שנשלחה, לא נמחקת',
                          child: Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: Color(0xA6000000),
                              shape: BoxShape.circle,
                            ),
                            child: const LineIcon(
                              ShellIcons.lock,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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
                          child: Tappable.circle(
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
                  child: Tappable(
                    key: const Key('add-photo'),
                    radius: 10,
                    onTap: onAdd,
                    child: CustomPaint(
                      painter: DashedBorder(t.line),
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
class PhotoSourceSheet extends StatelessWidget {
  const PhotoSourceSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget option(PhotoFrom from, String icon, String text) => Semantics(
      button: true,
      child: Tappable(
        key: Key('photo-from-${from.name}'),
        radius: 12,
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
        option(PhotoFrom.camera, ShellIcons.camera, 'צילום'),
        option(PhotoFrom.gallery, ShellIcons.gallery, 'בחירה מהגלריה'),
      ],
    );
  }
}

/// `textarea`: לפחות 96 גובה, מסגרת 1, רדיוס 12.
class NoteField extends StatelessWidget {
  const NoteField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.fieldKey = const Key('report-note'),
    this.maxLength,
  });

  /// בסיבה של תיקון: עד 200 (FR-48.7).
  final int? maxLength;
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  /// המפתח של שדה הטקסט עצמו.
  final Key fieldKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return TextField(
      key: fieldKey,
      controller: controller,
      onChanged: onChanged,
      maxLength: maxLength,
      minLines: 3,
      maxLines: 6,
      style: TextStyle(color: t.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: t.muted),
        counterText: '',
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
class CheckRow extends StatelessWidget {
  const CheckRow({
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
      child: Tappable(
        radius: 12,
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

class DashedBorder extends CustomPainter {
  const DashedBorder(this.color);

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
  bool shouldRepaint(DashedBorder oldDelegate) => oldDelegate.color != color;
}
