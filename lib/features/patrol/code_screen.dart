import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../admin/records_data.dart';
import '../torch/torch.dart';
import 'checkpoint_register.dart';
import 'code_image.dart';
import 'models.dart';
import 'patrol_controller.dart';
import 'patrol_scanner.dart';
import 'scan_feedback.dart';

// מסך הקוד לקב"ט (S-23, FR-44.2, FR-44.13, FR-44.14): ה-QR של נקודת ביקורת
// או של ברקוד התחלה וסיום, שיתוף להדפסה, רישום מדבקה קיימת והחלפת קוד.

const codeRegisteredLabel = 'קוד רשום';
const codeMissingLabel = 'הקוד עוד לא נרשם';
const replaceCodeLabel = 'החלפת קוד (הקוד הישן יפסיק לעבוד)';
const createCodeLabel = 'יצירת קוד חדש';
const registerExistingLabel = 'רישום מדבקה קיימת (סריקה)';
const shareLabel = 'שיתוף להדפסה';
const pasteHint =
    'הדביקו את הקוד במקום שרואים רק מקרוב, כדי שאי אפשר יהיה לסרוק מתמונה.';
const codeLoadFailed = 'לא הצלחנו לטעון את הקוד.';
const codeSaveFailed = 'לא הצלחנו לשמור את הקוד. נסו שוב.';
const codeReplaced = 'הקוד הוחלף. הדפיסו את המדבקה מחדש.';
const codeCreated = 'הקוד נוצר. אפשר להדפיס אותו.';
const codeShareFailed = 'לא הצלחנו לשתף את הקוד.';

/// פותח את מסך הקוד של [target]. [subtitle] מתחת לשם (השכבה והמערך, או מה
/// שהברקוד עושה).
Future<void> openCodeScreen(
  BuildContext context, {
  required Profile profile,
  required CodeTarget target,
  String subtitle = '',
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        CodeScreen(profile: profile, target: target, subtitle: subtitle),
  ),
);

enum _Confirm { none, register, replace }

class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({
    super.key,
    required this.profile,
    required this.target,
    this.subtitle = '',
  });

  final Profile profile;
  final CodeTarget target;
  final String subtitle;

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen> {
  late Future<String?> _load = _fetch();

  /// הקוד שנכתב כאן ועוד לא הגיע לשרת (בלי קליטה אי אפשר לקרוא אותו משם).
  String? _local;
  _Confirm _confirm = _Confirm.none;
  bool _busy = false;

  CodeTarget get _target => widget.target;

  Future<String?> _fetch() {
    final repo = ref.read(checkpointRepositoryProvider);
    return switch (_target) {
      PointTarget(:final pointId) => repo.loadCode(pointId),
      MarkerTarget(:final kind) => repo.loadMarkerCode(kind),
    };
  }

  void _reload() => setState(() {
    _local = null;
    _load = _fetch();
  });

  Future<void> _write(String code, {required String done}) async {
    setState(() => _busy = true);
    try {
      final all = ref.read(checkpointsProvider).value ?? const [];
      await commitWrite(
        saveCode(
          ref.read(checkpointRepositoryProvider),
          _target,
          code: code,
          updatedBy: widget.profile.uid,
          checkpoints: all,
        ),
        ref.read(networkProvider),
      );
      if (!mounted) return;
      setState(() {
        _local = code;
        _confirm = _Confirm.none;
      });
      toast(done);
    } catch (_) {
      toast(codeSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "החלפת קוד": קוד חדש בשתי לחיצות. כשאין קוד, "יצירת קוד חדש" בלחיצה אחת.
  Future<void> _replace(bool has) async {
    if (has && _confirm != _Confirm.replace) {
      setState(() => _confirm = _Confirm.replace);
      return;
    }
    await _write(newCheckpointCode(), done: has ? codeReplaced : codeCreated);
  }

  /// "רישום מדבקה קיימת": כשכבר יש קוד, קודם אישור (FR-44.14).
  Future<void> _register(bool has) async {
    if (has && _confirm != _Confirm.register) {
      setState(() => _confirm = _Confirm.register);
      return;
    }
    setState(() => _confirm = _Confirm.none);
    final code = await ref
        .read(torchControllerProvider.notifier)
        .duringScan(_scanSticker);
    if (code == null || !mounted) return;
    await _write(
      code,
      done: switch (_target) {
        PointTarget(:final name) => registeredMessage(name),
        MarkerTarget(:final kind) => registeredMarkerMessage(kind),
      },
    );
  }

  Future<String?> _scanSticker() async {
    if (!mounted) return null;
    return openScanner<String>(
      context,
      hint: registerHint,
      onCode: (read) async {
        final outcome = checkRegistration(
          read.code,
          checkpoints: await ref.read(checkpointsProvider.future),
          markers: await ref.read(markersProvider.future),
        );
        final kind = feedbackForRegister(outcome);
        switch (outcome) {
          case RegisterOk(:final code):
            return ScanVerdict(kind, code);
          case RegisterError(:final message):
            toast(message);
            return ScanVerdict.stay(kind);
        }
      },
    );
  }

  Future<void> _share(String code) async {
    try {
      await ref.read(shareCodeProvider)(code, _target.title);
    } catch (_) {
      toast(codeShareFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final has = hasCode(
      _target,
      ref.watch(checkpointsProvider).value ?? const [],
      ref.watch(markersProvider).value ?? const [],
    );
    return Scaffold(
      key: const Key('code-screen'),
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _target.title,
                          key: const Key('code-title'),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: t.ink,
                          ),
                        ),
                        if (widget.subtitle.isNotEmpty)
                          Text(
                            widget.subtitle,
                            style: TextStyle(fontSize: 14, color: t.muted),
                          ),
                      ],
                    ),
                  ),
                  GhostButton(
                    key: const Key('code-back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('חזרה'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: FutureBuilder<String?>(
                  future: _load,
                  builder: (context, snap) => _body(context, snap, has),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AsyncSnapshot<String?> snap, bool has) {
    final t = context.tokens;
    final code = _local ?? snap.data;
    final loading =
        _local == null && snap.connectionState != ConnectionState.done;
    final failed = _local == null && snap.hasError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            spacing: 14,
            children: [
              // QR על לבן, גם בערכה כהה: מצלמה צריכה ניגוד.
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: code != null && code.isNotEmpty
                      ? QrImageView(
                          key: const Key('code-qr'),
                          data: code,
                          version: QrVersions.auto,
                          padding: EdgeInsets.zero,
                          backgroundColor: Colors.white,
                          semanticsLabel: 'קוד QR של ${_target.title}',
                        )
                      : Center(
                          child: Text(
                            failed
                                ? codeLoadFailed
                                : loading && has
                                ? 'טוען…'
                                : codeMissingLabel,
                            key: const Key('code-empty'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ),
                ),
              ),
              Text(
                '${_target.title} · ${has ? codeRegisteredLabel : codeMissingLabel}',
                key: const Key('code-status'),
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
              ),
            ],
          ),
        ),
        if (failed)
          SecondaryButton(
            key: const Key('code-retry'),
            text: 'נסו שוב',
            onPressed: _reload,
          ),
        PrimaryButton(
          key: const Key('code-share'),
          text: shareLabel,
          onPressed: code == null || code.isEmpty ? null : () => _share(code),
        ),
        SecondaryButton(
          key: const Key('code-register'),
          text: _confirm == _Confirm.register
              ? registerReplaceWarning
              : registerExistingLabel,
          onPressed: _busy ? null : () => _register(has),
        ),
        SecondaryButton(
          key: const Key('code-replace'),
          text: !has
              ? createCodeLabel
              : _confirm == _Confirm.replace
              ? registerReplaceWarning
              : replaceCodeLabel,
          danger: has,
          onPressed: _busy ? null : () => _replace(has),
        ),
        Text(
          pasteHint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: t.muted),
        ),
      ],
    );
  }
}
