import 'package:flutter/material.dart';

import 'features/map/map_trial_screen.dart';

void main() {
  runApp(const GuardsApp());
}

class GuardsApp extends StatelessWidget {
  const GuardsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'בית האריזה – מערכת שומרים',
      debugShowCheckedModeBanner: false,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const MapTrialScreen(),
    );
  }
}
