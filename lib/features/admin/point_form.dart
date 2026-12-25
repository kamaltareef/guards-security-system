import 'package:flutter/foundation.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/pin.dart';
import '../map/models.dart';
import '../map/sub_chips.dart';
import 'point_draft.dart';

// טופס הנקודה (`PointForm.tsx` בסעיף 5.9), בתוך חלונית.

/// איך הטופס נסגר: למיקום במפה, או כי הנקודה נשמרה או נמחקה.
enum PointFormExit { place, done }

/// השגיאה ומצב "שומר…", משותפים לטופס ולמסך המיקום.
typedef FormStatus = ({String err, bool busy});

/// פעולה של כפתור. מחזירה איך לסגור את החלונית, או `null` כדי להישאר.
typedef FormAction = FutureOr<PointFormExit?> Function();

class PointForm extends StatefulWidget {
  const PointForm({
    super.key,
    required this.layer,
    required this.areas,
    required this.point,
    required this.draft,
    required this.status,
    required this.onChanged,
    required this.onPlace,
    required this.onSave,
    required this.onDelete,
    this.onOpenCode,
  });

  final Layer layer;
  final List<Area> areas;

  /// `null` בהוספה.
  final MapPoint? point;
  final PointDraft draft;
  final ValueListenable<FormStatus> status;
  final ValueChanged<PointDraft> onChanged;
  final FormAction onPlace;
  final FormAction onSave;
  final FormAction onDelete;

  /// פותח את מסך הקוד (S-23). רק לנקודה שכבר נקודת ביקורת (FR-44.1).
  final VoidCallback? onOpenCode;

  @override
  State<PointForm> createState() => _PointFormState();
}

typedef _DetailControllers = ({
  bool fixed,
  TextEditingController k,
  TextEditingController v,
});

class _PointFormState extends State<PointForm> {
  late PointDraft _draft = widget.draft;

  /// "לחצו שוב לאישור המחיקה". הטופס נבנה מחדש בכל פתיחה, ולכן לא נשאר (תקלה 2).
  bool _confirm = false;

  late final _name = TextEditingController(text: _draft.name);
  late final _desc = TextEditingController(text: _draft.desc);
  List<_DetailControllers> _details = [];

  Layer get _layer => widget.layer;

  @override
  void initState() {
    super.initState();
    _details = _controllersFor(_draft);
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _disposeDetails(_details);
    super.dispose();
  }

  /// שדות הסוג קודם (`withFields`), עם שם קבוע. השאר פרטים חופשיים.
  List<_DetailControllers> _controllersFor(PointDraft d) {
    final fixed = fieldsOf(_layer, d.subId);
    return [
      for (var i = 0; i < d.details.length; i++)
        (
          fixed: i < fixed.length && d.details[i].k == fixed[i],
          k: TextEditingController(text: d.details[i].k),
          v: TextEditingController(text: d.details[i].v),
        ),
    ];
  }

  static void _disposeDetails(List<_DetailControllers> list) {
    for (final c in list) {
      c.k.dispose();
      c.v.dispose();
    }
  }

  void _update(PointDraft d) {
    setState(() => _draft = d);
    widget.onChanged(d);
  }

  List<Detail> _detailsFromFields() => [
    for (final c in _details) (k: c.k.text, v: c.v.text),
  ];

  /// שינוי במבנה הפרטים (סוג, הוספה, הסרה): בונים את השדות מחדש.
  void _setDetailsStructure(PointDraft d) {
    final old = _details;
    _details = _controllersFor(d);
    _update(d);
    WidgetsBinding.instance.addPostFrameCallback((_) => _disposeDetails(old));
  }

  Future<void> _run(FormAction action) async {
    final exit = await action();
    if (exit != null && mounted) Navigator.of(context).pop(exit);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final point = widget.point;
    return Padding(
      // שהשדות לא יוסתרו מאחורי המקלדת.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        key: const Key('point-form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // `.card-head`
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              spacing: 12,
              children: [
                AppPin.card(color: hexColor(_layer.color), icon: _layer.icon),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        point?.name ?? 'הוספה',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: t.ink,
                        ),
                      ),
                      Text(
                        _layer.name,
                        style: TextStyle(fontSize: 14, color: t.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_layer.subs.isNotEmpty)
            _Field(
              label: 'סוג',
              child: _TypeGrid(
                layer: _layer,
                selected: _draft.subId,
                onPick: (id) => _setDetailsStructure(
                  withSub(
                    _draft.copyWith(details: _detailsFromFields()),
                    _layer,
                    id,
                  ),
                ),
              ),
            ),
          _Field(
            label: 'מערך',
            child: Semantics(
              label: 'בחירת מערך',
              child: ChipWrap(
                children: [
                  for (final a in widget.areas)
                    AppChip(
                      key: Key('form-area-${a.id}'),
                      text: a.name,
                      selected: _draft.areaId == a.id,
                      onPressed: () => _update(_draft.copyWith(areaId: a.id)),
                    ),
                ],
              ),
            ),
          ),
          _Field(
            label: 'שם',
            child: AppInput(
              key: const Key('point-name'),
              controller: _name,
              maxLength: 100,
              onChanged: (v) => _update(_draft.copyWith(name: v)),
            ),
          ),
          _Field(
            label: 'תיאור (רשות)',
            child: AppInput(
              key: const Key('point-desc'),
              controller: _desc,
              maxLength: 1000,
              hint: 'איפה בדיוק, ומה חשוב לדעת?',
              multiline: true,
              onChanged: (v) => _update(_draft.copyWith(desc: v)),
            ),
          ),
          _CheckpointToggle(
            on: _draft.checkpoint,
            onChanged: (v) => _update(_draft.copyWith(checkpoint: v)),
            onOpenCode: widget.onOpenCode,
          ),
          for (var i = 0; i < _details.length; i++)
            _details[i].fixed
                ? _Field(
                    key: ObjectKey(_details[i]),
                    label: '${_details[i].k.text} (רשות)',
                    child: AppInput(
                      key: Key('detail-$i'),
                      controller: _details[i].v,
                      maxLength: 300,
                      onChanged: (_) => _update(
                        _draft.copyWith(details: _detailsFromFields()),
                      ),
                    ),
                  )
                : _DetailRow(
                    key: ObjectKey(_details[i]),
                    index: i,
                    controllers: _details[i],
                    onChanged: () =>
                        _update(_draft.copyWith(details: _detailsFromFields())),
                    onRemove: () => _setDetailsStructure(
                      _draft.copyWith(
                        details: _detailsFromFields()..removeAt(i),
                      ),
                    ),
                  ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: GhostButton(
              key: const Key('add-detail'),
              onPressed: () => _setDetailsStructure(
                _draft.copyWith(
                  details: [..._detailsFromFields(), (k: '', v: '')],
                ),
              ),
              child: const Text('+ פרט נוסף'),
            ),
          ),
          // `margin-bottom: 18` של הכפתור, ו-`.err` מתחיל 8 מעל.
          const SizedBox(height: 18 - 8),
          ValueListenableBuilder(
            valueListenable: widget.status,
            builder: (context, status, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // `.err`: תמיד תופס שורה, כדי שהכפתורים לא יקפצו.
                Semantics(
                  liveRegion: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 14 * 1.5),
                    child: Text(
                      status.err,
                      key: const Key('point-error'),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTokens.danger,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (point == null)
                  PrimaryButton(
                    key: const Key('point-place'),
                    text: 'המשך: סימון במפה',
                    onPressed: status.busy ? null : () => _run(widget.onPlace),
                  )
                else ...[
                  const SizedBox(height: 20 - 14),
                  PrimaryButton(
                    key: const Key('point-save'),
                    text: status.busy ? 'שומר…' : 'שמירה',
                    onPressed: status.busy ? null : () => _run(widget.onSave),
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    key: const Key('point-move'),
                    text: 'שינוי המיקום במפה',
                    onPressed: status.busy ? null : () => _run(widget.onPlace),
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    key: const Key('point-delete'),
                    text: _confirm ? 'לחצו שוב לאישור המחיקה' : 'מחיקה',
                    danger: true,
                    onPressed: status.busy
                        ? null
                        : _confirm
                        ? () => _run(widget.onDelete)
                        : () => setState(() => _confirm = true),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.field`: כותרת (`label`, 500, רווח 8), ואחרי השדה רווח של 18.
class _Field extends StatelessWidget {
  const _Field({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
          child,
        ],
      ),
    );
  }
}

/// "נקודת ביקורת בסיור" (FR-44.1), ואם כבר נקודת ביקורת, הכניסה לקוד שלה.
class _CheckpointToggle extends StatelessWidget {
  const _CheckpointToggle({
    required this.on,
    required this.onChanged,
    required this.onOpenCode,
  });

  final bool on;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onOpenCode;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Semantics(
            toggled: on,
            label: 'נקודת ביקורת בסיור',
            child: Tappable(
              key: const Key('checkpoint-toggle'),
              radius: 12,
              onTap: () => onChanged(!on),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: t.surface,
                  border: Border.all(color: t.line),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Text(
                        'נקודת ביקורת בסיור',
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: t.ink,
                        ),
                      ),
                    ),
                    // מצב בלבד: הלחיצה היא של כל השורה.
                    ExcludeSemantics(
                      child: IgnorePointer(
                        child: Switch(value: on, onChanged: (_) {}),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onOpenCode != null)
            SecondaryButton(
              key: const Key('checkpoint-code'),
              text: 'קוד ה-QR של הנקודה',
              onPressed: onOpenCode,
            ),
        ],
      ),
    );
  }
}

/// `.types`: שני טורים של `.type-btn`, עם הסימון של כל סוג.
class _TypeGrid extends StatelessWidget {
  const _TypeGrid({
    required this.layer,
    required this.selected,
    required this.onPick,
  });

  final Layer layer;
  final String? selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < layer.subs.length; i += 2) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final s in layer.subs.skip(i).take(2))
                Expanded(child: _typeButton(context, s)),
              if (i + 1 >= layer.subs.length) const Expanded(child: SizedBox()),
            ],
          ),
        ),
      );
    }
    return Column(spacing: 8, children: rows);
  }

  Widget _typeButton(BuildContext context, SubLayer s) {
    final t = context.tokens;
    final on = selected == s.id;
    final m = markerOf(layer, s.id);
    return Semantics(
      button: true,
      selected: on,
      child: Tappable(
        key: Key('type-${s.id}'),
        radius: 12,
        onTap: () => onPick(s.id),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: t.surface,
            // נבחר: מסגרת 1.5 ועוד צל פנימי של 1.5 בצבע הדיו.
            border: Border.all(color: on ? t.ink : t.line, width: on ? 3 : 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 10,
            children: [
              AppPin.plain(color: m.color, icon: m.icon, fill: m.fill),
              Expanded(
                child: Text(
                  s.name,
                  style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.detail-row`: שם הפרט, תוכן, ו-×.
class _DetailRow extends StatelessWidget {
  const _DetailRow({
    super.key,
    required this.index,
    required this.controllers,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final _DetailControllers controllers;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            flex: 10,
            child: AppInput(
              key: Key('detail-name-$index'),
              controller: controllers.k,
              maxLength: 60,
              hint: 'שם הפרט',
              label: 'שם הפרט',
              onChanged: (_) => onChanged(),
            ),
          ),
          Expanded(
            flex: 14,
            child: AppInput(
              key: Key('detail-value-$index'),
              controller: controllers.v,
              maxLength: 300,
              hint: 'תוכן',
              label: 'תוכן הפרט',
              onChanged: (_) => onChanged(),
            ),
          ),
          GhostButton.icon(
            key: Key('detail-remove-$index'),
            label: 'הסרת הפרט',
            onPressed: onRemove,
            child: Text(
              '×',
              style: TextStyle(fontSize: 18, color: context.tokens.ink),
            ),
          ),
        ],
      ),
    );
  }
}
