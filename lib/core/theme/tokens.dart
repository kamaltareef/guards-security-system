import 'package:material_ui/material_ui.dart';

/// טוקני הצבע מחלק 7 במפרט. צבעי `color-mix` מחושבים מראש.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.ink,
    required this.muted,
    required this.line,
    required this.demoNoteBg,
    required this.tagOkBg,
    required this.tagOffBg,
    required this.shadow,
  });

  static const signal = Color(0xFFF2B705);
  static const signalInk = Color(0xFF1E1700);
  static const danger = Color(0xFFD93A3F);
  static const ok = Color(0xFF23915A);
  static const mapBackground = Color(0xFF2B3238);
  static const sheetBackdrop = Color(0x73050C12);
  static const photoBackdrop = Color(0xEB000000);

  static const light = AppTokens(
    bg: Color(0xFFE9EDF0),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF4F6F8),
    ink: Color(0xFF14202A),
    muted: Color(0xFF5A6977),
    line: Color(0xFFD2D9DF),
    demoNoteBg: Color(0xFFFDF2D2),
    tagOkBg: Color(0xFFD7EBE1),
    tagOffBg: Color(0xFFF9E1E2),
    shadow: BoxShadow(
      color: Color(0x2E0A1928),
      offset: Offset(0, 6),
      blurRadius: 24,
    ),
  );

  static const dark = AppTokens(
    bg: Color(0xFF0E171F),
    surface: Color(0xFF16222D),
    surface2: Color(0xFF1D2B37),
    ink: Color(0xFFE6EDF2),
    muted: Color(0xFF91A2B1),
    line: Color(0xFF2A3A47),
    demoNoteBg: Color(0xFF3E3D26),
    tagOkBg: Color(0xFF183635),
    tagOffBg: Color(0xFF332630),
    shadow: BoxShadow(
      color: Color(0x80000000),
      offset: Offset(0, 6),
      blurRadius: 24,
    ),
  );

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color ink;
  final Color muted;
  final Color line;
  final Color demoNoteBg;
  final Color tagOkBg;
  final Color tagOffBg;
  final BoxShadow shadow;

  @override
  AppTokens copyWith() => this;

  // מעבר בין מצבים מיידי, כמו ב-Web.
  @override
  AppTokens lerp(AppTokens? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension TokensOf on BuildContext {
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
}
