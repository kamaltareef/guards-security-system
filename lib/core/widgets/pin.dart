import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/tokens.dart';
import 'icons.dart';

/// `.pin` מהמפרט. אם יש [fill], עיגול טבעת בלי אייקון. אחרת עיגול בצבע עם
/// אייקון לבן. בנאים נפרדים לגדלים של כל הקשר.
class AppPin extends StatelessWidget {
  /// על המפה: 30×30 עם מסגרת לבנה.
  const AppPin({
    super.key,
    required this.color,
    this.icon,
    this.fill,
    this.selected = false,
    this.faint = false,
  }) : size = 30,
       iconSize = 16,
       border = 2,
       ring = 5;

  /// `.type-btn .pin`, `.records-title .pin`: 30×30 בלי מסגרת.
  const AppPin.plain({super.key, required this.color, this.icon, this.fill})
    : size = 30,
      iconSize = 16,
      border = 0,
      ring = 5,
      selected = false,
      faint = false;

  /// `.entry .pin`: 34×34 בלי מסגרת, אבל עם מסגרת בטבעת.
  const AppPin.entry({super.key, required this.color, this.icon, this.fill})
    : size = 34,
      iconSize = 16,
      border = fill == null ? 0 : 2,
      ring = 6,
      selected = false,
      faint = false;

  /// `.card-head .pin`: 40×40.
  const AppPin.card({super.key, required this.color, this.icon, this.fill})
    : size = 40,
      iconSize = 20,
      border = 2,
      ring = 7,
      selected = false,
      faint = false;

  final Color color;
  final String? icon;
  final Color? fill;
  final double size;
  final double iconSize;
  final double border;
  final double ring;
  final bool selected;
  final bool faint;

  @override
  Widget build(BuildContext context) {
    final svg = icon == null ? null : pinIcons[icon];
    Widget pin = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill ?? color,
        shape: BoxShape.circle,
        border: border == 0
            ? null
            : Border.all(color: Colors.white, width: border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x73000000),
            offset: Offset(0, 2),
            blurRadius: 6,
          ),
        ],
      ),
      child: fill != null
          ? DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: ring),
              ),
              child: const SizedBox.expand(),
            )
          : svg == null
          ? null
          : SvgPicture.string(svg, width: iconSize, height: iconSize),
    );
    if (selected) {
      pin = Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppTokens.signal, width: 3),
        ),
        child: pin,
      );
    }
    return faint ? Opacity(opacity: 0.5, child: pin) : pin;
  }
}
