import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// `Sheet`: חלונית שעולה מלמטה, עד 82% מהגובה, עם ידית. נבנית מחדש בכל פתיחה,
/// כך ששום אישור (כמו "לחצו שוב") לא נשאר אחרי סגירה (תקלה 2 בחלק 9).
/// [enableDrag] `false` בחלונית עם טופס ששואל לפני סגירה (`PopScope`): גרירה
/// למטה סוגרת ב-`Navigator.pop` ולא שואלת.
Future<T?> showAppSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool enableDrag = true,
}) {
  final t = context.tokens;
  // useSafeArea מוריד את השוליים מבפנים, ולכן לוקחים אותם מבחוץ, כמו
  // env(safe-area-inset-bottom) ב-Web. בלי זה השורה האחרונה נבלעת מתחת לפס הניווט.
  final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: enableDrag,
    backgroundColor: t.surface,
    barrierColor: AppTokens.sheetBackdrop,
    constraints: BoxConstraints(
      maxWidth: 720,
      maxHeight: MediaQuery.sizeOf(context).height * 0.82,
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 220),
      curve: Curves.ease,
    ),
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + bottomInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.fromLTRB(0, 4, 0, 14),
                decoration: BoxDecoration(
                  color: context.tokens.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            builder(context),
          ],
        ),
      ),
    ),
  );
}
