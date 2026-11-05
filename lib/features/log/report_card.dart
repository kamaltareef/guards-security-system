import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/photo_viewer.dart';
import '../../core/widgets/pin.dart';
import 'log_data.dart';

// `ReportCard` ב-`LogView.tsx`: הדיווח המלא, בחלונית.

class ReportCard extends StatelessWidget {
  const ReportCard({super.key, required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final r = entry.report;
    final type = r.type;
    return Column(
      key: const Key('report-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // `.card-head`
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            spacing: 12,
            children: [
              AppPin.card(color: type.color, icon: type.icon),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.label,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: t.ink,
                      ),
                    ),
                    Text(
                      '${r.guardName}, ${fmtDate(r.time)} בשעה ${fmtTime(r.time)}',
                      style: TextStyle(fontSize: 14, color: t.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // `dl.facts`, רק בסוג שיש בו אזעקה.
        if (type.alarm case final alarm?)
          Padding(
            padding: const EdgeInsets.only(bottom: 14 - 8),
            child: Table(
              columnWidths: const {
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
              },
              children: [
                _fact(context, alarm, r.alarm == true ? 'כן' : 'לא סומן'),
                if (r.alarmMode case final mode?)
                  _fact(context, 'סוג דריכה', mode.label),
              ],
            ),
          ),
        if (r.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(r.note, style: TextStyle(color: t.ink)),
          ),
        if (r.photos.isNotEmpty)
          _Photos(
            count: r.photos.length,
            local: entry.local,
            paths: [for (final p in r.photos) p.path],
          ),
      ],
    );
  }

  TableRow _fact(BuildContext context, String k, String v) {
    final t = context.tokens;
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 16, bottom: 8),
          child: Text(k, style: TextStyle(fontSize: 14, color: t.muted)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            v,
            style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
          ),
        ),
      ],
    );
  }
}

/// `.photos`: ריבועים ברשת של `minmax(86px, 1fr)`. לחיצה מגדילה.
class _Photos extends StatelessWidget {
  const _Photos({
    required this.count,
    required this.local,
    required this.paths,
  });

  final int count;
  final List<Uint8List>? local;
  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final columns = ((c.maxWidth + 8) / (86 + 8)).floor().clamp(1, 99);
        final side = (c.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < count; i++)
              SizedBox.square(
                key: Key('card-photo-$i'),
                dimension: side,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: local != null
                      ? _Thumb(bytes: local![i], index: i)
                      : _ServerThumb(path: paths[i], index: i),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// תמונה מהשרת: ריבוע ריק בטעינה, ובכישלון "לא נטענה" ולחיצה מנסה שוב (פער 24).
class _ServerThumb extends ConsumerWidget {
  const _ServerThumb({required this.path, required this.index});

  final String path;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final photo = ref.watch(reportPhotoProvider(path));
    return switch (photo) {
      AsyncValue(:final value?) => _Thumb(bytes: value, index: index),
      AsyncValue(hasError: true) => Semantics(
        button: true,
        child: GestureDetector(
          key: Key('photo-retry-$index'),
          behavior: HitTestBehavior.opaque,
          onTap: () => ref.invalidate(reportPhotoProvider(path)),
          child: ColoredBox(
            color: t.surface2,
            child: Center(
              child: Text(
                'לא נטענה\nלחצו לנסות שוב',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: t.muted, height: 1.4),
              ),
            ),
          ),
        ),
      ),
      _ => ColoredBox(color: t.surface2),
    };
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes, required this.index});

  final Uint8List bytes;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: Key('photo-open-$index'),
        onTap: () => showPhotoViewer(context, bytes),
        child: ColoredBox(
          color: context.tokens.surface2,
          child: Image.memory(
            bytes,
            fit: BoxFit.cover,
            cacheWidth: 300,
            gaplessPlayback: true,
            semanticLabel: 'תמונה ${index + 1}',
          ),
        ),
      ),
    );
  }
}
