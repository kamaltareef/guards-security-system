import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/pin.dart';
import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../map/map_coords.dart';
import '../map/models.dart';
import '../map/sub_chips.dart';
import '../patrol/checkpoint_register.dart';
import '../patrol/code_screen.dart';
import '../patrol/models.dart';
import '../patrol/patrol_controller.dart';
import 'place_on_map.dart';
import 'point_draft.dart';
import 'point_form.dart';
import 'records_data.dart';

// הלשונית "שכבות" (`RecordsView.tsx` בסעיף 5.9), לקב"ט: כל מה שיש בכל שכבה.
// הוספה: טופס, ואז מיקום ידני במפה.

/// `RecordsView`: טעינה ושגיאה, ואחר כך הרשימה (`Records`).
class RecordsView extends ConsumerWidget {
  const RecordsView({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(mapDataProvider);
    if (map.value case final data?) {
      return _Records(data: data, profile: profile);
    }
    return _Empty(map.hasError ? 'לא הצלחנו לטעון את הרשומות.' : 'טוען…');
  }
}

/// מה שעורכים עכשיו. [id] נקבע בפתיחה, כך שניסיון חוזר אחרי כישלון לא יוצר
/// נקודה כפולה.
class _Editing {
  _Editing({
    required this.layer,
    required this.point,
    required this.id,
    required this.draft,
  });

  final Layer layer;
  final MapPoint? point;
  final String id;
  PointDraft draft;
  bool placing = false;
}

class _Records extends ConsumerStatefulWidget {
  const _Records({required this.data, required this.profile});

  final MapData data;
  final Profile profile;

  @override
  ConsumerState<_Records> createState() => _RecordsState();
}

class _RecordsState extends ConsumerState<_Records> {
  RecordsFilter _filter = const RecordsFilter();
  _Editing? _editing;
  final _status = ValueNotifier<FormStatus>((err: '', busy: false));

  MapData get _data => widget.data;

  @override
  void dispose() {
    _status.dispose();
    super.dispose();
  }

  void _setStatus({String? err, bool? busy}) => _status.value = (
    err: err ?? _status.value.err,
    busy: busy ?? _status.value.busy,
  );

  // ---- עריכה ----

  /// נקודת הביקורת של הנקודה שבעריכה, אם יש.
  Checkpoint? _checkpointOf(String id) =>
      checkpointOf(id, ref.read(checkpointsProvider).value ?? const []);

  /// בשמירה מחכים שנקודות הביקורת ייטענו: בלעדיהן נקודה שכבר נקודת ביקורת
  /// נראית כמו חדשה, והקוד שלה היה מוחלף.
  Future<Checkpoint?> _loadedCheckpointOf(String id) async =>
      checkpointOf(id, await ref.read(checkpointsProvider.future));

  void _open(Layer layer, MapPoint? point) {
    _editing = _Editing(
      layer: layer,
      point: point,
      id: point?.id ?? ref.read(mapRepositoryProvider).newPointId(),
      draft: point == null
          ? emptyDraft(layer, _filter.areaId)
          : draftFromPoint(point, layer, checkpoint: _checkpointOf(point.id)),
    );
    _setStatus(err: '', busy: false);
    _showForm();
  }

  Future<void> _showForm() async {
    final e = _editing;
    if (e == null) return;
    final exit = await showAppSheet<PointFormExit>(
      context,
      (_) => PointForm(
        layer: e.layer,
        areas: _data.areas,
        point: e.point,
        draft: e.draft,
        status: _status,
        onChanged: (d) => e.draft = d,
        onPlace: _toPlace,
        onSave: _saveWithoutMove,
        onDelete: _remove,
        onOpenCode: e.point == null || _checkpointOf(e.id) == null
            ? null
            : () => openCodeScreen(
                context,
                profile: widget.profile,
                target: PointTarget(pointId: e.id, name: e.point!.name),
                subtitle: '${e.layer.name} · ${_areaName(e.draft.areaId)}',
              ),
      ),
    );
    if (!mounted) return;
    if (exit == PointFormExit.place && _editing == e) {
      setState(() => e.placing = true);
    }
  }

  /// `toPlace`: בדיקת הטופס, ואז שלב המיקום.
  PointFormExit? _toPlace() {
    final e = _editing!;
    final problem = validateDraft(e.draft, e.layer);
    _setStatus(err: problem);
    return problem.isEmpty ? PointFormExit.place : null;
  }

  /// `saveWithoutMove`: בעריכה, בלי הזזה. אם המערך השתנה חייבים למקם מחדש.
  Future<PointFormExit?> _saveWithoutMove() async {
    final e = _editing!;
    final p = e.point!;
    final problem = validateDraft(e.draft, e.layer);
    if (problem.isNotEmpty) {
      _setStatus(err: problem);
      return null;
    }
    if (e.draft.areaId != p.areaId) return _toPlace();
    // מיקום שנבחר במפה ונשמר בטיוטה (פער 6), ואם לא, המיקום הקיים.
    final at = e.draft.placedHere;
    return await _save(at == null ? p.xy : XY(at.x, at.y))
        ? PointFormExit.done
        : null;
  }

  String _areaName(String? id) {
    for (final a in _data.areas) {
      if (a.id == id) return a.name;
    }
    return '';
  }

  Future<bool> _save(XY at) async {
    final e = _editing!;
    _setStatus(err: '', busy: true);
    try {
      final write = pointWrite(
        e.draft,
        layer: e.layer,
        at: at,
        by: widget.profile.uid,
      );
      final result = await commitWrite(
        ref.read(mapRepositoryProvider).setPoint(e.id, write),
        ref.read(networkProvider),
      );
      // "נקודת ביקורת בסיור" (FR-44.1): אחרי שהנקודה נשמרה, כי הכללים דורשים
      // שהיא קיימת.
      final cp = checkpointWriteFor(
        draft: e.draft,
        pointId: e.id,
        existing: await _loadedCheckpointOf(e.id),
        updatedBy: widget.profile.uid,
      );
      if (cp != null) {
        await commitWrite(
          ref.read(checkpointRepositoryProvider).setCheckpoint(cp),
          ref.read(networkProvider),
        );
      }
      toast(saveMessage(result, e.draft.name));
      if (mounted) setState(() => _editing = null);
      _setStatus(busy: false);
      return true;
    } catch (_) {
      _setStatus(err: 'לא הצלחנו לשמור. נסו שוב.', busy: false);
      return false;
    }
  }

  Future<PointFormExit?> _remove() async {
    final e = _editing!;
    final p = e.point!;
    _setStatus(busy: true);
    try {
      final result = await commitWrite(
        ref.read(mapRepositoryProvider).deletePoint(p.id),
        ref.read(networkProvider),
      );
      toast(deleteMessage(result, p.name));
      if (mounted) setState(() => _editing = null);
      _setStatus(busy: false);
      return PointFormExit.done;
    } catch (_) {
      _setStatus(err: 'לא הצלחנו למחוק. נסו שוב.', busy: false);
      return null;
    }
  }

  /// "חזרה לטופס": כל מה שמולא נשמר, וגם המיקום שנבחר (פער 6).
  void _back(Placed? placed) {
    final e = _editing!;
    setState(() {
      if (placed != null) e.draft = e.draft.copyWith(placed: placed);
      e.placing = false;
    });
    _setStatus(err: '');
    _showForm();
  }

  Future<void> _saveFromMap(Placed placed) async {
    final e = _editing!;
    e.draft = e.draft.copyWith(placed: placed);
    await _save(XY(placed.x, placed.y));
  }

  // ---- תצוגה ----

  @override
  Widget build(BuildContext context) {
    // נשאר מחובר כל עוד הלשונית פתוחה, כדי שהטופס יידע מה כבר נקודת ביקורת.
    ref.watch(checkpointsProvider);
    // התמונה נטענת מראש, כדי שהמיקום במפה ייפתח מיד.
    final image = ref.watch(mapImageProvider);
    final e = _editing;
    if (e != null && e.placing) {
      return PlaceOnMap(
        data: _data,
        image: image,
        layer: e.layer,
        draft: e.draft,
        point: e.point,
        status: _status,
        onBack: _back,
        onSave: _saveFromMap,
      );
    }
    return _list(context);
  }

  Widget _list(BuildContext context) {
    final t = context.tokens;
    final f = _filter;
    final visible = visiblePoints(_data, f);
    final chosen = _data.layers.where((l) => f.layers.contains(l.id));
    final muted = TextStyle(fontSize: 15, color: t.muted);
    return SingleChildScrollView(
      key: const Key('records-view'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          Text(
            'שכבות',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: t.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'כל מה שיש בכל שכבה. מה שמוסיפים כאן מופיע מיד במפה אצל כולם.',
            style: muted,
          ),
          const SizedBox(height: 18),
          const _FilterTitle('מערכים', first: true),
          Semantics(
            label: 'סינון לפי מערך',
            child: ChipWrap(
              children: [
                AppChip(
                  key: const Key('area-all'),
                  text: 'כל האתר',
                  selected: f.areaId == null,
                  onPressed: () => setState(() => _filter = f.withArea(null)),
                ),
                for (final a in _data.areas)
                  AppChip(
                    key: Key('area-${a.id}'),
                    text: a.name,
                    selected: f.areaId == a.id,
                    onPressed: () => setState(() => _filter = f.withArea(a.id)),
                  ),
              ],
            ),
          ),
          const _FilterTitle('שכבות'),
          Semantics(
            label: 'סינון לפי שכבה',
            child: ChipWrap(
              children: [
                AppChip(
                  key: const Key('layer-all'),
                  text: 'כל השכבות',
                  selected: f.layers.isEmpty,
                  onPressed: () => setState(() => _filter = f.allLayers()),
                ),
                for (final l in _data.layers)
                  AppChip(
                    key: Key('layer-${l.id}'),
                    text: l.name,
                    dotColor: hexColor(l.color),
                    count: layerCount(visible, l),
                    selected: f.layers.contains(l.id),
                    onPressed: () => setState(() => _filter = f.toggleLayer(l)),
                  ),
              ],
            ),
          ),
          for (final l in chosen)
            if (subGroups(l, visible).length >= 2) ...[
              _FilterTitle('תתי-שכבה: ${l.name}'),
              SubChips(
                layer: l,
                points: visible,
                hidden: f.hiddenSubs,
                wrap: true,
                onToggle: (subs) =>
                    setState(() => _filter = f.toggleSubs(subs)),
              ),
            ],
          for (final l in shownLayers(_data, f))
            _layerSection(context, l, visible),
        ],
      ),
    );
  }

  Widget _layerSection(BuildContext context, Layer l, List<MapPoint> visible) {
    final t = context.tokens;
    final r = layerRecords(l, visible, _filter);
    return Container(
      key: Key('records-${l.id}'),
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // `.head-row`
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Row(
                  spacing: 10,
                  children: [
                    AppPin.plain(color: hexColor(l.color), icon: l.icon),
                    Flexible(
                      child: Text(
                        '${l.name} (${r.count})',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: t.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              GhostButton(
                key: Key('add-${l.id}'),
                onPressed: () => _open(l, null),
                child: const Text('+ הוספה'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (r.empty case final empty?)
            Text(
              empty,
              key: Key('records-empty-${l.id}'),
              style: TextStyle(fontSize: 14, color: t.muted),
            ),
          for (final g in r.groups) ...[
            if (g.sub != null || l.subs.isNotEmpty)
              // `.day`
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text(
                  '${g.sub?.name ?? noSubTitle} (${g.points.length})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: t.muted,
                  ),
                ),
              ),
            for (final p in g.points) _row(context, l, p),
          ],
        ],
      ),
    );
  }

  /// `.entry`: סיכה, שם, `{מערך} · {תיאור}`, ותגית "לדוגמה".
  Widget _row(BuildContext context, Layer l, MapPoint p) {
    final t = context.tokens;
    final m = markerOf(l, p.subId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        child: Tappable(
          key: Key('record-${p.id}'),
          radius: 12,
          onTap: () => _open(l, p),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                AppPin.entry(color: m.color, icon: m.icon, fill: m.fill),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: t.ink,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          recordSubtitle(_data, p),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: t.muted),
                        ),
                      ),
                      if (p.status == 'demo')
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: AppTag('לדוגמה'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.filter-title`: קו מעל (חוץ מהראשון, אחרי `.lead`), 14, 500.
class _FilterTitle extends StatelessWidget {
  const _FilterTitle(this.text, {this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: EdgeInsets.only(top: first ? 0 : 12, bottom: 8),
      padding: EdgeInsets.only(top: first ? 0 : 12),
      decoration: first
          ? null
          : BoxDecoration(
              border: Border(top: BorderSide(color: t.line)),
            ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: t.muted,
        ),
      ),
    );
  }
}

/// `.empty`.
class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16 + 40, 16, 40),
        child: Text(
          text,
          key: const Key('records-message'),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.tokens.muted),
        ),
      ),
    );
  }
}
