import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// כל לחיצה באפליקציה: `InkWell` (בקשת המשתמש), ולא `GestureDetector`.
///
/// ה-`InkWell` מונח מעל [child], כי רוב הכפתורים מציירים רקע אטום משלהם
/// (`Container` עם `decoration`), ורקע כזה מסתיר דיו שמצויר מתחתיו. כל השטח
/// של [child] לחיץ. [radius] הוא הרדיוס של הכפתור, כדי שהדיו לא יצא מהפינות.
class Tappable extends StatelessWidget {
  const Tappable({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = 0,
  }) : circle = false;

  /// לכפתור עגול.
  const Tappable.circle({super.key, required this.onTap, required this.child})
    : radius = 0,
      circle = true;

  final VoidCallback? onTap;
  final Widget child;
  final double radius;
  final bool circle;

  // אפור ניטרלי: נראה גם על רקע בהיר וגם על כפתור נבחר (רקע כהה).
  static const _splash = Color(0x33808080);
  static const _highlight = Color(0x1A808080);

  @override
  Widget build(BuildContext context) {
    return Stack(
      // הילד מקבל את האילוצים של ההורה כמו שהם, כאילו אין Stack.
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              // ב-Theme הדיו כבוי (`NoSplash`), ולכן קובעים אותו כאן.
              splashFactory: InkRipple.splashFactory,
              splashColor: _splash,
              highlightColor: _highlight,
              customBorder: circle
                  ? const CircleBorder()
                  : RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// בסיס לכפתורים: לחיצה עם [Tappable], וכבוי בשקיפות, כמו ב-Web.
class _Pressable extends StatelessWidget {
  const _Pressable({
    required this.onPressed,
    required this.child,
    required this.radius,
    this.disabledOpacity = 0.45,
    this.label,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final double radius;
  final double disabledOpacity;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Tappable(
        onTap: onPressed,
        radius: radius,
        child: Opacity(opacity: enabled ? 1 : disabledOpacity, child: child),
      ),
    );
  }
}

/// `.ghost`, ועם [GhostButton.icon] גם `.icon-btn`.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.onPressed, required this.child})
    : padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      label = null,
      active = false;

  const GhostButton.icon({
    super.key,
    required this.onPressed,
    required this.child,
    required String this.label,
    this.active = false,
  }) : padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 5);

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsets padding;
  final String? label;

  /// מודגש ברקע `signal`: הפנס דולק. לא במקור.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return _Pressable(
      onPressed: onPressed,
      radius: 8,
      disabledOpacity: 0.4,
      label: label,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: active ? AppTokens.signal : null,
          border: Border.all(color: active ? AppTokens.signal : t.line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: 14, color: t.ink),
          child: child,
        ),
      ),
    );
  }
}

/// `.primary`.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.text, this.onPressed});

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onPressed: onPressed,
      radius: 12,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTokens.signal,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppTokens.signalInk,
          ),
        ),
      ),
    );
  }
}

/// `.secondary`, ועם [danger] גם `.secondary.danger`.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.text,
    this.onPressed,
    this.danger = false,
  });

  final String text;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return _Pressable(
      onPressed: onPressed,
      radius: 12,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: danger ? AppTokens.danger : t.ink,
          ),
        ),
      ),
    );
  }
}

/// `.chip`: נקודת צבע, טקסט, ומספר. נבחר בצבעים הפוכים.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.text,
    required this.selected,
    this.onPressed,
    this.dotColor,
    this.dots = const [],
    this.count,
    this.small = false,
  });

  final String text;
  final bool selected;
  final VoidCallback? onPressed;
  final Color? dotColor;

  /// כמה נקודות צבע, לקבוצה של תתי-שכבה. `fill` מצייר טבעת (`.dot.ring`).
  final List<({Color color, Color? fill})> dots;
  final int? count;

  /// `.chips.subs .chip`.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final foreground = selected ? t.surface : t.ink;
    return _Pressable(
      onPressed: onPressed,
      radius: 999,
      disabledOpacity: 0.4,
      child: Container(
        padding: small
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 5)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? t.ink : t.surface,
          border: Border.all(color: selected ? t.ink : t.line),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            for (final d in [
              if (dotColor != null) (color: dotColor!, fill: null),
              ...dots,
            ])
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: d.fill ?? d.color,
                  shape: BoxShape.circle,
                  border: d.fill == null
                      ? null
                      : Border.all(color: d.color, width: 2.5),
                  boxShadow: d.fill != null
                      ? [BoxShadow(color: t.surface, spreadRadius: 1)]
                      : selected
                      ? [BoxShadow(color: t.surface, spreadRadius: 2)]
                      : null,
                ),
              ),
            Text(
              text,
              style: TextStyle(fontSize: small ? 13 : 14, color: foreground),
            ),
            if (count != null)
              Opacity(
                opacity: 0.7,
                child: Text(
                  '$count',
                  style: TextStyle(fontSize: 12, color: foreground),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum TagKind { normal, ok, off }

/// `.tag`.
class AppTag extends StatelessWidget {
  const AppTag(this.text, {super.key, this.kind = TagKind.normal});

  final String text;
  final TagKind kind;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (background, foreground) = switch (kind) {
      TagKind.normal => (t.surface2, t.muted),
      TagKind.ok => (t.tagOkBg, AppTokens.ok),
      TagKind.off => (t.tagOffBg, AppTokens.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 12, color: foreground)),
    );
  }
}
