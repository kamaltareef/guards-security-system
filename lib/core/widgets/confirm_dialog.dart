import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'controls.dart';

/// שאלת אישור (`window.confirm` במקור, שאין לו עיצוב משלו). בנוי מאותם חלקים
/// כמו החלונית: רקע `surface`, רדיוס 18, אותו רקע כהה מאחור, וכפתורי
/// `.secondary`. [danger] צובע את כפתור האישור באדום, כמו מחיקה.
/// מחזיר `true` רק באישור; ביטול, לחיצה בחוץ או "חזרה" מחזירים `false`.
/// בלי [dismissible] לחיצה בחוץ ו"חזרה" לא סוגרות, וצריך לבחור.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String text,
  required String confirm,
  String cancel = 'ביטול',
  bool danger = false,
  bool dismissible = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: AppTokens.sheetBackdrop,
    barrierDismissible: dismissible,
    builder: (context) {
      final t = context.tokens;
      return PopScope(
        canPop: dismissible,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            backgroundColor: t.surface,
            surfaceTintColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      text,
                      key: const Key('confirm-text'),
                      style: TextStyle(fontSize: 16, height: 1.5, color: t.ink),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: SecondaryButton(
                            key: const Key('confirm-cancel'),
                            text: cancel,
                            onPressed: () => Navigator.of(context).pop(false),
                          ),
                        ),
                        Expanded(
                          child: SecondaryButton(
                            key: const Key('confirm-ok'),
                            text: confirm,
                            danger: danger,
                            onPressed: () => Navigator.of(context).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  return ok == true;
}
