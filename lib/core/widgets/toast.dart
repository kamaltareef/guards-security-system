import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

// `Toast` (סעיף 11 בהשלמות): הודעה קצרה למטה. מופיעה ונעלמת בלי אנימציה, אחרי
// 2,200ms. הודעה חדשה מחליפה את הקודמת ומאפסת את הטיימר. לחיצה עליה לא סוגרת,
// וגם מעבר לשונית לא. מעל החלונית ומעל התמונה המוגדלת.

const toastDuration = Duration(milliseconds: 2200);

/// כל קריאה מקדמת את המונה, כך שגם אותה הודעה פעמיים מאפסת את הטיימר.
final _messages = ValueNotifier<(int, String)>((0, ''));

/// `toast(text)`.
void toast(String text) => _messages.value = (_messages.value.$1 + 1, text);

/// `<Toaster/>`: עוטף את כל האפליקציה (`MaterialApp.builder`).
class Toaster extends StatefulWidget {
  const Toaster({super.key, required this.child});

  final Widget child;

  @override
  State<Toaster> createState() => _ToasterState();
}

class _ToasterState extends State<Toaster> {
  String _text = '';
  bool _show = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _messages.addListener(_onToast);
  }

  void _onToast() {
    setState(() {
      _text = _messages.value.$2;
      _show = true;
    });
    _timer?.cancel();
    _timer = Timer(toastDuration, () {
      if (mounted) setState(() => _show = false);
    });
  }

  @override
  void dispose() {
    _messages.removeListener(_onToast);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Stack(
      children: [
        widget.child,
        if (_show)
          Positioned(
            left: 16,
            right: 16,
            bottom: 84 + MediaQuery.viewPaddingOf(context).bottom,
            child: IgnorePointer(
              child: Center(
                child: Semantics(
                  liveRegion: true,
                  // בלי Material אין סגנון טקסט של האפליקציה (זה מעל ה-Navigator).
                  child: Material(
                    type: MaterialType.transparency,
                    child: Container(
                      key: const Key('toast'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: t.ink,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: t.surface,
                          fontWeight: FontWeight.w500,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
