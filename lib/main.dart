import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/shell.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'core/widgets/brand_mark.dart';
import 'core/widgets/toast.dart';
import 'data/backend.dart';
import 'data/firebase/firebase_start.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/session.dart';

Future<void> main() async {
  final backend = Backend.fromEnvironment();
  if (backend != Backend.mock) {
    WidgetsFlutterBinding.ensureInitialized();
    await startFirebase(backend);
  }
  runApp(const ProviderScope(child: GuardsApp()));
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
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: Toaster(child: child!),
        ),
        home: const _Root(),
      ),
    );
  }
}

/// `App.tsx`: טעינה, כניסה, או המעטפת.
class _Root extends ConsumerWidget {
  const _Root();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(sessionProvider).value) {
      null => const _Splash(),
      SignedOut() => const LoginScreen(),
      // מפתח לפי משתמש: כניסה מחדש בונה מעטפת חדשה, כמו טעינת הדף ב-Web.
      SessionReady(:final profile) => Shell(
        key: ValueKey(profile.uid),
        profile: profile,
      ),
    };
  }
}

/// `.brand-mark` של 56×56 במרכז.
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tokens.bg,
      body: const Center(child: BrandMark.large()),
    );
  }
}
