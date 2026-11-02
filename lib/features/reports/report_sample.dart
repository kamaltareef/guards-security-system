import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/pin.dart';

// מסך דוגמה לשלב 1 בחלק 10 במפרט: בודק את העיצוב מול הצילום. בלי לוגיקה של דיווח.

const _types = [
  ('close', 'סגירת שערים', Color(0xFF2B74D0), 'lock'),
  ('open', 'פתיחת שערים', Color(0xFF1F8A50), 'unlock'),
  ('patrol', 'סיור', Color(0xFF55687A), 'walk'),
  ('incident', 'אירוע חריג', Color(0xFFD93A3F), 'alert'),
  ('problem', 'בעיה / תקלה', Color(0xFFC9771A), 'wrench'),
];

class ReportSample extends StatefulWidget {
  const ReportSample({super.key});

  @override
  State<ReportSample> createState() => _ReportSampleState();
}

class _ReportSampleState extends State<ReportSample> {
  String _type = 'close';
  bool _alarm = true;
  String _mode = 'full';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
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
        for (var row = 0; row < _types.length; row += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  for (var i = row; i < row + 2; i++)
                    Expanded(
                      child: i < _types.length
                          ? _typeButton(_types[i])
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        const _Label('תמונות'),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: 1 / 3,
            child: AspectRatio(aspectRatio: 1, child: _addPhoto(context)),
          ),
        ),
        const SizedBox(height: 18),
        _CheckRow(
          text: 'אזעקה נדרכה',
          value: _alarm,
          onTap: () => setState(() => _alarm = !_alarm),
        ),
        if (_alarm)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, top: 8),
            child: Column(
              spacing: 6,
              children: [
                for (final (id, name) in const [
                  ('full', 'דריכה מלאה'),
                  ('house2', 'דרוכה לבית 2'),
                  ('house1', 'דרוכה לבית 1'),
                ])
                  _CheckRow(
                    text: name,
                    value: _mode == id,
                    radio: true,
                    onTap: () => setState(() => _mode = id),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 18),
        const _Label('הערה (רשות)'),
        TextField(
          minLines: 3,
          maxLines: 6,
          style: TextStyle(color: t.ink),
          decoration: InputDecoration(
            hintText: 'משהו שכדאי לדעת?',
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
        ),
        const SizedBox(height: 18),
        PrimaryButton(text: 'שליחת דיווח', onPressed: () {}),
      ],
    );
  }

  Widget _typeButton((String, String, Color, String) type) {
    final t = context.tokens;
    final (id, name, color, icon) = type;
    final selected = _type == id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _type = id),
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
            AppPin.plain(color: color, icon: icon),
            Expanded(
              child: Text(
                name,
                style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addPhoto(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(
      painter: _DashedBorder(t.line),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 4,
        children: [
          LineIcon(ShellIcons.camera, size: 26, color: t.muted),
          Text('הוספת תמונה', style: TextStyle(fontSize: 13, color: t.muted)),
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

/// `.check`: שורה עם תיבת סימון או רדיו של 22×22.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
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
    return GestureDetector(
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
                border: Border.all(color: value ? t.ink : t.muted, width: 1.5),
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
