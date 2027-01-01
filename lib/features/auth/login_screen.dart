import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/brand_mark.dart';
import '../../core/widgets/controls.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import 'session.dart';
import 'setup_screen.dart';

// `Login.tsx` (סעיף 5.4 במפרט).

/// `loginError`.
String loginError(Object e) {
  final code = e is AuthFailure ? e.code : null;
  return switch (code) {
    'auth/invalid-credential' ||
    'auth/wrong-password' ||
    'auth/user-not-found' ||
    'auth/invalid-email' => 'תעודת הזהות לא רשומה במערכת. לרישום פנו לקב"ט.',
    'auth/user-disabled' => inactiveNotice,
    'auth/too-many-requests' => 'יותר מדי ניסיונות. נסו שוב בעוד כמה דקות.',
    'auth/network-request-failed' => 'אין חיבור לרשת. נסו שוב כשיש קליטה.',
    _ => 'משהו השתבש. נסו שוב.',
  };
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  final _focus = FocusNode();

  /// מתחיל מההודעה של הניתוק (`takeNotice`).
  late String _err = ref.read(noticeProvider);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // אסור לשנות provider בזמן בנייה, ולכן המחיקה אחרי הפריים.
    Future.microtask(() {
      if (mounted) ref.read(noticeProvider.notifier).clear();
    });
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _id.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final id = normalizeIsraeliId(_id.text);
    if (id == null) {
      setState(() => _err = 'מספר תעודת הזהות לא תקין.');
      return;
    }
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .signIn(idToEmail(id), idToPassword(id));
      // בהצלחה `busy` נשאר, והמסך מתחלף.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = loginError(e);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // משתמש לא פעיל מנותק מיד אחרי הכניסה, והמסך הזה לא מתחלף. ב-Web הדף
    // נטען מחדש ומציג את ההודעה; כאן מקשיבים לה.
    ref.listen(noticeProvider, (_, notice) {
      if (notice.isEmpty) return;
      setState(() {
        _err = notice;
        _busy = false;
      });
      ref.read(noticeProvider.notifier).clear();
    });
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: BrandMark.large(),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'מערכת שומרים\nבית האריזה',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      color: t.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'כניסה עם תעודת זהות. רק מי שהקב"ט רשם יכול להיכנס.',
                    style: TextStyle(fontSize: 15, color: t.muted),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'תעודת זהות',
                    style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
                  ),
                  const SizedBox(height: 8),
                  _IdField(
                    controller: _id,
                    focusNode: _focus,
                    onSubmitted: _submit,
                  ),
                  const SizedBox(height: 18 - 8),
                  // `.err`: תמיד תופס שורה, כדי שהכפתור לא יקפוץ.
                  Semantics(
                    liveRegion: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 14 * 1.5),
                      child: Text(
                        _err,
                        key: const Key('login-error'),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppTokens.danger,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  PrimaryButton(
                    key: const Key('login-submit'),
                    text: _busy ? 'מתחבר…' : 'כניסה',
                    onPressed: _busy ? null : _submit,
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: Tappable(
                      key: const Key('login-setup'),
                      onTap: _busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SetupScreen(),
                              ),
                            ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'הקמת האתר',
                          style: TextStyle(
                            fontSize: 14,
                            color: t.muted,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `input.digits`: ספרות משמאל לימין, צמודות לימין, עם ריווח בין הספרות.
class _IdField extends StatelessWidget {
  const _IdField({
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const fontSize = 16.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            key: const Key('login-id'),
            controller: controller,
            focusNode: focusNode,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            autofillHints: const [AutofillHints.username],
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            maxLength: 9,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => onSubmitted(),
            style: TextStyle(
              fontSize: fontSize,
              color: t.ink,
              letterSpacing: fontSize * 0.12,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            cursorColor: t.ink,
            decoration: const InputDecoration(
              isCollapsed: true,
              counterText: '',
              border: InputBorder.none,
              contentPadding: EdgeInsets.all(12),
            ),
          ),
        ),
        // `:focus-visible`: מסגרת של 3 בצבע הסימון, במרחק 2 מהשדה.
        if (focusNode.hasFocus)
          Positioned.fill(
            left: -5,
            top: -5,
            right: -5,
            bottom: -5,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: AppTokens.signal, width: 3),
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
