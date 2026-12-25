import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../reports/models.dart';
import 'checklist_data.dart';
import 'models.dart';

// `TemplateEditor.tsx`: עריכת רשימת המשימות של המשמרת (קב"ט). עובד על עותק של
// הרשימה מרגע הפתיחה (פער 33, כמו במקור), ונבנה מחדש בכל פתיחה של החלונית.

/// "איך מסמנים": `null` הוא "סימון בלבד".
const _links = <(ReportType?, String)>[
  (null, 'סימון בלבד'),
  (ReportType.patrol, 'סיור'),
  (ReportType.close, 'סגירת שערים'),
  (ReportType.open, 'פתיחת שערים'),
];

class TemplateEditor extends ConsumerStatefulWidget {
  const TemplateEditor({super.key, required this.profile, required this.items});

  final Profile profile;
  final List<ChecklistItem> items;

  @override
  ConsumerState<TemplateEditor> createState() => _TemplateEditorState();
}

/// משימה בעריכה, עם השדות שלה.
class _Edit {
  _Edit(ChecklistItem i)
    : id = i.id,
      title = TextEditingController(text: i.title),
      time = TextEditingController(text: i.time),
      link = i.link;

  final String id;
  final TextEditingController title;
  final TextEditingController time;
  ReportType? link;

  ChecklistItem get item =>
      ChecklistItem(id: id, title: title.text, time: time.text, link: link);

  void dispose() {
    title.dispose();
    time.dispose();
  }
}

class _TemplateEditorState extends ConsumerState<TemplateEditor> {
  late final List<_Edit> _items = [for (final i in widget.items) _Edit(i)];
  String _err = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final e in _items) {
      e.dispose();
    }
    super.dispose();
  }

  void _move(int i, int d) => setState(() {
    final e = _items.removeAt(i);
    _items.insert(i + d, e);
  });

  void _remove(int i) => setState(() => _items.removeAt(i).dispose());

  void _add() => setState(
    () => _items.add(
      _Edit(ChecklistItem(id: newItemId(), title: '', time: '', link: null)),
    ),
  );

  Future<void> _save() async {
    final checked = validateTemplate([for (final e in _items) e.item]);
    if (checked.items == null) {
      setState(() => _err = checked.error);
      return;
    }
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await saveTemplate(
        checklist: ref.read(checklistRepositoryProvider),
        profile: widget.profile,
        items: checked.items!,
      );
      toast('הרשימה נשמרה');
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _err = 'השמירה נכשלה. נסו שוב.';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      // שהשדות לא יוסתרו מאחורי המקלדת.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        key: const Key('template-editor'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'עריכת רשימה',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: t.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'אותה רשימה לכל לילה. השעה היא להכוונה בלבד.',
            style: TextStyle(fontSize: 15, color: t.muted),
          ),
          const SizedBox(height: 18),
          for (final (i, e) in _items.indexed)
            _ItemEditor(
              key: ObjectKey(e),
              index: i,
              edit: e,
              first: i == 0,
              last: i == _items.length - 1,
              onLink: (l) => setState(() => e.link = l),
              onUp: () => _move(i, -1),
              onDown: () => _move(i, 1),
              onRemove: () => _remove(i),
            ),
          SecondaryButton(
            key: const Key('add-item'),
            text: '+ משימה',
            onPressed: _add,
          ),
          const SizedBox(height: 18 - 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 14 * 1.5),
            child: Text(
              _err,
              key: const Key('template-error'),
              style: const TextStyle(fontSize: 14, color: AppTokens.danger),
            ),
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            key: const Key('save-template'),
            text: _busy ? 'שומר…' : 'שמירת הרשימה',
            onPressed: _busy ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// `.edit-item`.
class _ItemEditor extends StatelessWidget {
  const _ItemEditor({
    super.key,
    required this.index,
    required this.edit,
    required this.first,
    required this.last,
    required this.onLink,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final int index;
  final _Edit edit;
  final bool first;
  final bool last;
  final ValueChanged<ReportType?> onLink;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface2,
        border: Border.all(color: t.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: _Field(
                  key: Key('item-title-$index'),
                  controller: edit.title,
                  hint: 'שם המשימה',
                ),
              ),
              SizedBox(
                // 24 ריווח פנימי, ועוד מקום ל-"22:30" שגדל עם הגופן. באנדרואיד
                // 14 ומעלה ההגדלה לא לינארית, ולכן מודדים לפי גודל הגופן של
                // השדה עצמו ולא לפי 60.
                width: 24 + 60 * _timeGrow(context),
                child: _Field(
                  key: Key('item-time-$index'),
                  controller: edit.time,
                  hint: 'שעה',
                  time: true,
                ),
              ),
            ],
          ),
          Semantics(
            label: 'איך מסמנים',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (link, label) in _links)
                  AppChip(
                    key: Key('item-link-$index-${link?.value ?? 'none'}'),
                    text: label,
                    dotColor: link?.color,
                    selected: edit.link == link,
                    onPressed: () => onLink(link),
                  ),
              ],
            ),
          ),
          // `.edit-actions`: בצד של סוף השורה. כשאין מקום (גופן גדול) יורדים שורה.
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              GhostButton(
                key: Key('item-up-$index'),
                onPressed: first ? null : onUp,
                child: const Text('למעלה'),
              ),
              GhostButton(
                key: Key('item-down-$index'),
                onPressed: last ? null : onDown,
                child: const Text('למטה'),
              ),
              GhostButton(
                key: Key('item-remove-$index'),
                onPressed: onRemove,
                child: const Text(
                  'הסרה',
                  style: TextStyle(color: AppTokens.danger),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// כמה גדל הגופן של שדה השעה (`bodyLarge`, ברירת המחדל של `TextField`).
double _timeGrow(BuildContext context) {
  final size = Theme.of(context).textTheme.bodyLarge?.fontSize ?? 16;
  return MediaQuery.textScalerOf(context).scale(size) / size;
}

/// `input[type=text]`, ובשעה גם `.digits` ממורכז (משמאל לימין, עם ריווח).
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.controller,
    required this.hint,
    this.time = false,
  });

  final TextEditingController controller;
  final String hint;
  final bool time;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final field = TextField(
      controller: controller,
      textAlign: time ? TextAlign.center : TextAlign.start,
      maxLength: time ? 5 : null,
      keyboardType: time ? TextInputType.number : TextInputType.text,
      inputFormatters: time
          ? [
              TextInputFormatter.withFunction((_, v) {
                final text = formatTimeInput(v.text);
                return TextEditingValue(
                  text: text,
                  selection: TextSelection.collapsed(offset: text.length),
                );
              }),
            ]
          : null,
      style: TextStyle(
        color: t.ink,
        letterSpacing: time ? 16 * 0.12 : null,
        fontFeatures: time ? const [FontFeature.tabularFigures()] : null,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: t.muted, letterSpacing: 0),
        counterText: '',
        isDense: true,
        filled: true,
        fillColor: t.surface,
        contentPadding: const EdgeInsets.all(12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: t.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTokens.signal, width: 3),
        ),
      ),
    );
    return time
        ? Directionality(textDirection: TextDirection.ltr, child: field)
        : field;
  }
}
