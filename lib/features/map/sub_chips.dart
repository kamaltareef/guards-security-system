import 'package:flutter/material.dart';

import '../../core/widgets/controls.dart';
import 'models.dart';

/// קבוצה של תתי-שכבה (לפי `group ?? name`), רק כאלה שיש להן נקודות.
typedef SubGroup = ({String name, List<SubLayer> subs, int count});

List<SubGroup> subGroups(Layer layer, Iterable<MapPoint> points) {
  final counts = <String, int>{};
  for (final p in points) {
    if (p.layerId == layer.id && p.subId != null) {
      counts[p.subId!] = (counts[p.subId!] ?? 0) + 1;
    }
  }
  final groups = <String, List<SubLayer>>{};
  for (final s in layer.subs) {
    if ((counts[s.id] ?? 0) == 0) continue;
    (groups[s.group ?? s.name] ??= []).add(s);
  }
  return [
    for (final e in groups.entries)
      (
        name: e.key,
        subs: e.value,
        count: e.value.fold(0, (n, s) => n + counts[s.id]!),
      ),
  ];
}

/// אם אף אחת מהקבוצה לא מוסתרת, מסתיר את כולן; אחרת מציג את כולן.
Set<String> toggleHidden(Set<String> hidden, List<SubLayer> subs) {
  final ids = subs.map((s) => s.id);
  final noneHidden = ids.every((id) => !hidden.contains(id));
  return noneHidden ? {...hidden, ...ids} : hidden.difference(ids.toSet());
}

/// מוריד הסתרה של תתי-השכבה של השכבה.
Set<String> showWhole(Set<String> hidden, Layer layer) =>
    hidden.difference(layer.subs.map((s) => s.id).toSet());

/// שורת צ'יפים של תתי-שכבה. מוצגת רק כשיש שתי בחירות ומעלה. דולק = לא מוסתר.
class SubChips extends StatelessWidget {
  const SubChips({
    super.key,
    required this.layer,
    required this.points,
    required this.hidden,
    required this.onToggle,
  });

  final Layer layer;
  final Iterable<MapPoint> points;
  final Set<String> hidden;
  final ValueChanged<List<SubLayer>> onToggle;

  @override
  Widget build(BuildContext context) {
    final groups = subGroups(layer, points);
    if (groups.length < 2) return const SizedBox.shrink();
    return Semantics(
      label: 'תתי-שכבה של ${layer.name}',
      child: ChipRow(
        children: [
          for (final g in groups)
            AppChip(
              text: g.name,
              small: true,
              count: g.count,
              selected: g.subs.every((s) => !hidden.contains(s.id)),
              dots: [for (final s in g.subs) _dotOf(layer, s)],
              onPressed: () => onToggle(g.subs),
            ),
        ],
      ),
    );
  }

  static ({Color color, Color? fill}) _dotOf(Layer layer, SubLayer sub) {
    final m = markerOf(layer, sub.id);
    return (color: m.color, fill: m.fill);
  }
}

/// `.chips`: שורה שגוללת לרוחב, עד שולי המסך.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.children, this.inset = 12});

  final List<Widget> children;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 2),
      child: Row(spacing: 8, children: children),
    );
  }
}
