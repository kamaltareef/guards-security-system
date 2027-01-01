import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ids.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/brand_mark.dart';
import '../../core/widgets/controls.dart';
import '../../data/backend.dart';
import '../../data/providers.dart';
import '../admin/users_data.dart';
import 'session.dart';
import 'setup_data.dart';

/// S-32, הקמת האתר: הקב"ט הראשון, או שחזור גישה, עם קוד חד-פעמי.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String _err = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _id, _phone, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final checked = checkSetup(
      name: _name.text,
      idNumber: _id.text,
      phone: _phone.text,
      code: _code.text,
      realProject: ref.read(backendProvider) == Backend.firebase,
    );
    final setup = checked.setup;
    if (setup == null) return setState(() => _err = checked.err);
    setState(() {
      _err = '';
      _busy = true;
    });
    final notice = ref.read(noticeProvider.notifier);
    try {
      await setUpOfficer(
        ref.read(setupRepositoryProvider),
        ref.read(networkProvider),
        setup,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = setupError(e);
        _busy = false;
      });
      return;
    }
    // מכאן הקב"ט רשום והקוד נוצל. אם הכניסה נכשלה, נכנסים ממסך הכניסה.
    final id = setup.user.idNumber;
    try {
      await ref
          .read(authRepositoryProvider)
          .signIn(idToEmail(id), idToPassword(id));
    } catch (_) {
      notice.set('ההקמה הושלמה. אפשר להיכנס עם תעודת הזהות.');
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _field(String label, Widget input) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: context.tokens.ink,
          ),
        ),
        input,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // באמצע ההקמה "חזרה" לא סוגרת: התשובה עוד צריכה להופיע כאן.
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        key: const Key('setup-screen'),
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
                      'הקמת האתר',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: t.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'לקב"ט הראשון בלבד. את הקוד מקבלים ממנהל המערכת.',
                      style: TextStyle(fontSize: 15, color: t.muted),
                    ),
                    const SizedBox(height: 18),
                    _field(
                      'שם מלא',
                      AppInput(
                        key: const Key('setup-name'),
                        controller: _name,
                        maxLength: maxNameLength,
                        enabled: !_busy,
                        onChanged: (_) {},
                      ),
                    ),
                    _field(
                      'תעודת זהות',
                      AppInput(
                        key: const Key('setup-id'),
                        controller: _id,
                        maxLength: 9,
                        digits: true,
                        keyboardType: TextInputType.number,
                        enabled: !_busy,
                        onChanged: (_) {},
                      ),
                    ),
                    _field(
                      'טלפון נייד',
                      AppInput(
                        key: const Key('setup-phone'),
                        controller: _phone,
                        maxLength: 14,
                        digits: true,
                        hint: '050-1234567',
                        keyboardType: TextInputType.phone,
                        enabled: !_busy,
                        onChanged: (_) {},
                      ),
                    ),
                    _field(
                      'קוד הקמה',
                      AppInput(
                        key: const Key('setup-code'),
                        controller: _code,
                        // עם מקפים ועם רווחים מהדבקה.
                        maxLength: 30,
                        digits: true,
                        hint: 'XXXX-XXXX-XXXX-XXXX',
                        // בלי הצעות מקלדת, כדי שהקוד לא יישמר במילון שלה.
                        keyboardType: TextInputType.visiblePassword,
                        enabled: !_busy,
                        onChanged: (_) {},
                      ),
                    ),
                    Semantics(
                      liveRegion: true,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 14 * 1.5),
                        child: Text(
                          _err,
                          key: const Key('setup-error'),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppTokens.danger,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    PrimaryButton(
                      key: const Key('setup-submit'),
                      text: _busy ? 'מקים…' : 'הקמה וכניסה',
                      onPressed: _busy ? null : _submit,
                    ),
                    const SizedBox(height: 10),
                    SecondaryButton(
                      key: const Key('setup-back'),
                      text: 'חזרה',
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
