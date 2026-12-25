import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// `input[type=text]` ו-`textarea`: מסגרת 1, רדיוס 12, ריווח 12. עם [digits]
/// גם `.digits`: משמאל לימין, מרווח `.12em` וספרות ברוחב קבוע (ת.ז וטלפון).
class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    required this.controller,
    required this.maxLength,
    required this.onChanged,
    this.hint,
    this.label,
    this.multiline = false,
    this.digits = false,
    this.keyboardType,
    this.enabled = true,
  });

  final TextEditingController controller;
  final int maxLength;
  final ValueChanged<String> onChanged;
  final String? hint;

  /// שם לקורא מסך, כשאין כותרת גלויה.
  final String? label;
  final bool multiline;
  final bool digits;
  final TextInputType? keyboardType;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final spacing = digits ? 16 * 0.12 : null;
    final numbers = digits ? const [FontFeature.tabularFigures()] : null;
    final field = TextField(
      controller: controller,
      enabled: enabled,
      maxLength: maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      onChanged: onChanged,
      autocorrect: false,
      keyboardType: keyboardType,
      // `.digits` מיושר לימין גם כשהוא משמאל לימין.
      textAlign: digits ? TextAlign.right : TextAlign.start,
      minLines: multiline ? 3 : 1,
      maxLines: multiline ? 6 : 1,
      style: TextStyle(
        color: t.ink,
        letterSpacing: spacing,
        fontFeatures: numbers,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: t.muted,
          letterSpacing: spacing,
          fontFeatures: numbers,
        ),
        counterText: '',
        isDense: true,
        filled: true,
        fillColor: t.surface,
        contentPadding: const EdgeInsets.all(12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: t.line),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: t.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTokens.signal, width: 3),
        ),
      ),
    );
    final directed = digits
        ? Directionality(textDirection: TextDirection.ltr, child: field)
        : field;
    return label == null ? directed : Semantics(label: label, child: directed);
  }
}
