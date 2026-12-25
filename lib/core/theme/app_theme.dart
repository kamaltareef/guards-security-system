import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// בחירת מצב התצוגה. `system` עוקב אחרי הטלפון, כמו בלי `pkh_theme` ב-Web.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

ThemeData _build(AppTokens t, Brightness brightness) {
  return ThemeData(
    brightness: brightness,
    fontFamily: 'Rubik',
    scaffoldBackgroundColor: t.bg,
    extensions: [t],
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppTokens.signal,
      brightness: brightness,
      surface: t.surface,
      onSurface: t.ink,
      error: AppTokens.danger,
    ),
    textTheme: TextTheme(
      bodyMedium: TextStyle(fontSize: 16, height: 1.5, color: t.ink),
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
}

final lightTheme = _build(AppTokens.light, Brightness.light);
final darkTheme = _build(AppTokens.dark, Brightness.dark);
