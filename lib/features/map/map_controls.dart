import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

// כפתורי הזום וההתאמה של Leaflet, בפינה השמאלית למטה (פיזית). המראה הוא
// `leaflet.css` בטלפון (`.leaflet-touch`), בלי התאמה למצב כהה.

const _fitIcon =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';

const _pressed = Color(0xFFF4F4F4);

class MapControls extends StatelessWidget {
  const MapControls({
    super.key,
    this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
    this.canZoomIn = true,
    this.canZoomOut = true,
  });

  /// בלי זה רק כפתורי הזום, כמו ב-`PlaceOnMap`.
  final VoidCallback? onFit;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final bool canZoomIn;
  final bool canZoomOut;

  @override
  Widget build(BuildContext context) {
    // בפינות התחתונות Leaflet מכניס פקד חדש לפני הקודמים, ולכן "התאמה למסך"
    // מעל הזום, כקופסה נפרדת.
    return Positioned(
      left: 10,
      bottom: 10,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onFit != null) ...[
            _Bar(
              children: [
                _MapButton(
                  tooltip: 'התאמה למסך',
                  onPressed: onFit,
                  child: SvgPicture.string(_fitIcon, width: 16, height: 16),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          _Bar(
            children: [
              _MapButton(
                tooltip: 'הגדלה',
                onPressed: canZoomIn ? onZoomIn : null,
                glyph: '+',
              ),
              _MapButton(
                tooltip: 'הקטנה',
                onPressed: canZoomOut ? onZoomOut : null,
                glyph: '−',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `.leaflet-bar`: מסגרת של 2 בשחור 20%, רדיוס 4, וקו `#ccc` בין הכפתורים.
class _Bar extends StatelessWidget {
  const _Bar({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0x33000000), width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const SizedBox(
                  width: 30,
                  height: 1,
                  child: ColoredBox(color: Color(0xFFCCCCCC)),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.onPressed,
    this.glyph,
    this.child,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final String? glyph;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: enabled ? Colors.white : _pressed,
          child: InkWell(
            onTap: onPressed,
            highlightColor: _pressed,
            splashFactory: NoSplash.splashFactory,
            child: SizedBox(
              width: 30,
              height: 30,
              child: Center(
                child:
                    child ??
                    Text(
                      glyph!,
                      // `bold 22px 'Lucida Console', Monaco, monospace`
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontFamilyFallback: const ['Lucida Console', 'Monaco'],
                        color: enabled ? Colors.black : const Color(0xFFBBBBBB),
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1,
                      ),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
