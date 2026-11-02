import 'package:flutter/material.dart';

import 'app/shell.dart';
import 'core/theme/app_theme.dart';

void main() {
  runApp(const GuardsApp());
}

class GuardsApp extends StatelessWidget {
  const GuardsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'בית האריזה – מערכת שומרים',
        debugShowCheckedModeBanner: false,
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: mode,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const Shell(),
      ),
    );
  }
}
