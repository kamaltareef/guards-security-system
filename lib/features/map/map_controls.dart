import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// כפתורי הזום וההתאמה של Leaflet, בפינה השמאלית למטה (פיזית).

const _fitIcon =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';

class MapControls extends StatelessWidget {
  const MapControls({
    super.key,
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  final VoidCallback onFit;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  static const _glyph = TextStyle(
    color: Colors.black,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1,
  );

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 10,
      bottom: 10,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MapButton(
            tooltip: 'התאמה למסך',
            onPressed: onFit,
            child: SvgPicture.string(_fitIcon, width: 16, height: 16),
          ),
          const SizedBox(height: 10),
          _MapButton(
            tooltip: 'הגדלה',
            onPressed: onZoomIn,
            child: const Text('+', style: _glyph),
          ),
          _MapButton(
            tooltip: 'הקטנה',
            onPressed: onZoomOut,
            child: const Text('−', style: _glyph),
          ),
        ],
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(width: 34, height: 34, child: Center(child: child)),
        ),
      ),
    );
  }
}
