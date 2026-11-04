import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import '../core/widgets/brand_mark.dart';
import '../core/widgets/controls.dart';
import '../core/widgets/icons.dart';
import '../features/map/map_view.dart';
import '../features/map/mock_map_data.dart';
import '../features/reports/report_sample.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.body);

  final String label;
  final String icon;
  final Widget body;
}

const _soon = _NotBuiltYet();

/// כל המסכים נשארים בנויים (`IndexedStack`), כדי שהמצב שלהם יישמר במעבר בין
/// לשוניות. בינתיים עם משתמש מדומה ובלי כניסה.
final _tabs = <_Tab>[
  _Tab('מפה', ShellIcons.map, MapView(data: mockMapData)),
  _Tab('דיווח', ShellIcons.report, ReportSample()),
  _Tab('יומן משמרת', ShellIcons.log, _soon),
  _Tab("צ'ק ליסט", ShellIcons.checklist, _soon),
  _Tab('שכבות', ShellIcons.records, _soon),
  _Tab('שומרים', ShellIcons.users, _soon),
];

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: t.bg,
        body: Center(
          // `#app`: עד רוחב 720, ממורכז.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(dark: dark),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    sizing: StackFit.expand,
                    children: [for (final tab in _tabs) tab.body],
                  ),
                ),
                _TabBar(
                  selected: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12 + MediaQuery.paddingOf(context).top,
        16,
        12,
      ),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Row(
              spacing: 10,
              children: [
                const BrandMark(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'בית האריזה',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          color: t.ink,
                        ),
                      ),
                      Text(
                        'קב"ט לדוגמה, קב"ט',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: t.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          GhostButton.icon(
            key: const Key('theme-toggle'),
            label: dark ? 'מעבר למצב בהיר' : 'מעבר למצב כהה',
            onPressed: () =>
                themeMode.value = dark ? ThemeMode.light : ThemeMode.dark,
            child: LineIcon(
              dark ? ShellIcons.sun : ShellIcons.moon,
              size: 20,
              color: t.ink,
            ),
          ),
          GhostButton(onPressed: () {}, child: const Text('יציאה')),
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.line)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: _TabButton(
                tab: _tabs[i],
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _Tab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected ? t.ink : t.muted;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          // בלי זה העמודה מתכווצת לרוחב הטקסט ונצמדת לתחילת התא.
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 3,
                children: [
                  LineIcon(tab.icon, size: 22, color: color),
                  Text(
                    tab.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 11.5, // 13 כשיש פחות משש לשוניות
                      color: color,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Positioned.fill(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: FractionallySizedBox(
                    widthFactor: 0.44, // 28% מכל צד
                    child: Container(
                      height: 3,
                      decoration: const BoxDecoration(
                        color: AppTokens.signal,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotBuiltYet extends StatelessWidget {
  const _NotBuiltYet();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text('עוד לא נבנה', style: TextStyle(color: context.tokens.muted)),
    );
  }
}
