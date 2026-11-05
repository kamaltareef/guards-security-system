import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/pin.dart';
import 'map_camera.dart';
import 'map_controls.dart';
import 'map_coords.dart';
import 'models.dart';
import 'sub_chips.dart';

// מסך המפה, לפי סעיף 5.5 במפרט (MapView ו-SiteMapView).

const _chevronBack = '<path d="M6 3l5 5-5 5"/>';
const _chevronDown = '<path d="M4 6l4 4 4-4"/>';
const _mask = Color(0x9E081018); // #081018 בשקיפות 62%

class MapView extends StatefulWidget {
  const MapView({super.key, required this.data});

  final MapData data;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  final _controller = MapController();
  bool _ready = false;

  /// הגבולות: ההתנגדות מתחילה [_edge] פיקסלים לפני קצה התמונה, והמצלמה לא
  /// עוברת את הקצה עצמו. כך לא רואים את רקע המפה מסביב לתמונה (בקשת המשתמש;
  /// במקור `maxBounds` של התמונה ועוד 200, ו-`minZoom` מתחת להתאמה לכל התמונה).
  late final _bounds = ViscousBounds(
    imageBounds(_site.width, _site.height, -_edge),
    limit: imageBounds(_site.width, _site.height),
  );
  static const _edge = 150;
  Size? _size;

  /// אנימציה של 0.25 שנייה, כמו הזום וההזזה של Leaflet.
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  )..addListener(_onAnimTick);
  LatLngTween? _animCenter;
  Tween<double>? _animZoom;

  /// `null` = כל האתר.
  String? _areaId;

  /// בכניסה אף שכבה לא נבחרת, והבחירה נשמרת במעבר בין מערכים.
  Set<String> _selLayers = {};
  Set<String> _hiddenSubs = {};
  String? _pointId;

  /// הזום הכי רחוק: הגבולות מכסים את כל המפה. תלוי בגודל המפה במסך.
  double get _minZoom =>
      _ready ? snapZoomUp(_bounds.coverZoomOf(_controller.camera)) : -8;

  /// אותו מופע בין בניות: MapOptions חדש נחשב שינוי אפשרויות.
  late final MapOptions _options = _buildOptions();

  MapData get _data => widget.data;
  SiteMap get _site => _data.site;
  Area? get _area => _data.area(_areaId);

  LatLng _ll(XY p) => xyToLatLng(p, _site.height);

  // ---- נתונים לתצוגה ----

  Iterable<MapPoint> _areaPoints(String areaId) =>
      _data.points.where((p) => p.areaId == areaId);

  /// הנקודות שמוצגות: במערך, בשכבות שנבחרו, ולא בתת-שכבה מוסתרת.
  List<MapPoint> get _shown {
    final area = _area;
    if (area == null) return const [];
    return sortPoints(
      _data,
      _areaPoints(area.id).where(
        (p) =>
            _selLayers.contains(p.layerId) &&
            (p.subId == null || !_hiddenSubs.contains(p.subId)),
      ),
    );
  }

  /// השכבות שיש להן נקודות במערך.
  List<Layer> _layersIn(String areaId) {
    final ids = _areaPoints(areaId).map((p) => p.layerId).toSet();
    return _data.layers.where((l) => ids.contains(l.id)).toList();
  }

  // ---- מצלמה ----

  MapOptions _buildOptions() => MapOptions(
    crs: const CrsSimple(),
    backgroundColor: AppTokens.mapBackground,
    initialCenter: _ll(
      XY(
        (_site.focus.x1 + _site.focus.x2) / 2,
        (_site.focus.y1 + _site.focus.y2) / 2,
      ),
    ),
    initialZoom: 0,
    initialCameraFit: _fitFor(null),
    cameraConstraint: _bounds,
    // הגבול האמיתי ב-`_bounds`. בצביטה אפשר לעבור את `_minZoom` עד קצה
    // התמונה (`bounceAtZoomLimits`), ובשחרור המפה חוזרת.
    minZoom: -8,
    maxZoom: _maxZoom,
    interactionOptions: const InteractionOptions(
      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
    ),
    onMapReady: _onMapReady,
    onMapEvent: _onMapEvent,
    onTap: _onMapTap,
  );

  static const _maxZoom = 3.0;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _onMapEvent(MapEvent e) {
    if (e is MapEventMoveStart &&
        (e.source == MapEventSource.dragStart ||
            e.source == MapEventSource.multiFingerGestureStart)) {
      _anim.stop();
      _bounds.mode = BoundsMode.viscous;
    } else if (e is MapEventFlingAnimationEnd ||
        e is MapEventFlingAnimationNotStarted ||
        e is MapEventDoubleTapZoomEnd) {
      _settle();
    }
    _syncButtons(e.camera.zoom);
  }

  /// סוף מחווה: הזום מתעגל לרבע ונחתך לטווח (`_limitZoom`), והמפה גולשת
  /// חזרה לתוך הגבולות (`_panInsideMaxBounds`).
  void _settle() {
    final camera = _controller.camera;
    final zoom = limitZoom(camera.zoom, _minZoom, _maxZoom);
    final target = _bounds.inside(camera.withPosition(zoom: zoom));
    final offset =
        camera.projectAtZoom(target.center, zoom) -
        camera.projectAtZoom(camera.center, zoom);
    if (zoom == camera.zoom && offset.distance < 0.5) {
      _bounds.mode = BoundsMode.hard;
      return;
    }
    _animateTo(target.center, zoom, free: true);
  }

  void _animateTo(LatLng center, double zoom, {required bool free}) {
    final camera = _controller.camera;
    _animCenter = LatLngTween(begin: camera.center, end: center);
    _animZoom = Tween(begin: camera.zoom, end: zoom);
    _bounds.mode = free ? BoundsMode.free : BoundsMode.hard;
    _anim.forward(from: 0).whenCompleteOrCancel(() {
      if (_bounds.mode == BoundsMode.free) _bounds.mode = BoundsMode.hard;
    });
  }

  void _onAnimTick() {
    final t = Curves.easeOut.transform(_anim.value);
    _controller.move(_animCenter!.transform(t), _animZoom!.transform(t));
  }

  void _stopAnim() {
    _anim.stop();
    _bounds.mode = BoundsMode.hard;
  }

  // מצב הכפתורים בגבולות הזום (`leaflet-disabled`).
  bool _canZoomIn = true;
  bool _canZoomOut = true;

  void _syncButtons(double zoom) {
    final canIn = zoom < _maxZoom;
    final canOut = zoom > _minZoom;
    if (canIn == _canZoomIn && canOut == _canZoomOut) return;
    setState(() {
      _canZoomIn = canIn;
      _canZoomOut = canOut;
    });
  }

  /// `fitTo`: מערך עם padding של 24, כל האתר (או שטח בלי פוליגון) אל `focus` עם 6.
  SnappedFit _fitFor(Area? area) {
    final poly = area?.poly;
    if (poly != null) {
      return SnappedFit(boundsOf(poly, _site.height), 24, minZoom: _minZoom);
    }
    final f = _site.focus;
    return SnappedFit(
      boundsOf([XY(f.x1, f.y1), XY(f.x2, f.y2)], _site.height),
      6,
      minZoom: _minZoom,
    );
  }

  void _onMapReady() {
    _ready = true;
    // ההתאמה הראשונה נעשתה בלי `_minZoom`, כי עוד לא היה גודל.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  void _fit() {
    if (!_ready) return;
    _stopAnim();
    _controller.fitCamera(_fitFor(_area));
    _syncButtons(_controller.camera.zoom);
  }

  /// המפה גדלה או קטנה (למשל עוד שורת תתי-שכבה): הזום הכי רחוק משתנה.
  void _onResize(Size size) {
    if (size == _size) return;
    _size = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_ready) return;
      _settle();
      _syncButtons(_controller.camera.zoom);
    });
  }

  /// `zoomIn` / `zoomOut`: צעד של 1, דרך `_limitZoom`, באנימציה סביב המרכז.
  void _zoomBy(double delta) {
    if (!_ready) return;
    final camera = _controller.camera;
    final zoom = limitZoom(camera.zoom + delta, _minZoom, _maxZoom);
    if (zoom == camera.zoom) return;
    _animateTo(camera.center, zoom, free: false);
  }

  /// `focusPoint`: זום של לפחות 1, ואז הזזה של 22% מגובה המפה, כדי שהנקודה
  /// תישאר גלויה מעל הכרטיס.
  void _focusPoint(MapPoint p) {
    if (!_ready) return;
    _stopAnim();
    final camera = _controller.camera;
    final zoom = math.max(camera.zoom, 1.0);
    final projected = camera.projectAtZoom(_ll(p.xy), zoom);
    final center = camera.unprojectAtZoom(
      projected + Offset(0, camera.size.height * 0.22),
      zoom,
    );
    _controller.move(center, zoom);
  }

  // ---- פעולות ----

  void _selectArea(String? id) {
    setState(() {
      _areaId = id;
      _pointId = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  void _onMapTap(TapPosition _, LatLng latLng) {
    final area = _area;
    // בכל האתר המבנים לחיצים, וכך גם בשטח החיצוני (מקווקווים).
    if (area != null && area.poly != null) return;
    final xy = latLngToXY(latLng, _site.width, _site.height);
    for (final a in _data.areas) {
      final poly = a.poly;
      if (poly != null && insidePolygon(xy, poly)) {
        _selectArea(a.id);
        return;
      }
    }
  }

  void _toggleLayer(Layer layer) {
    setState(() {
      _selLayers = _selLayers.contains(layer.id)
          ? ({..._selLayers}..remove(layer.id))
          : {..._selLayers, layer.id};
      // בשני הכיוונים: שכבה שנבחרת מחדש מופיעה שלמה.
      _hiddenSubs = showWhole(_hiddenSubs, layer);
    });
  }

  /// "הכול" משפיע רק על השכבות שיש להן נקודות במערך, ומאפס את כל ההסתרות.
  void _toggleAll(List<Layer> present) {
    final allOn = _allOn(present);
    setState(() {
      final next = {..._selLayers};
      for (final l in present) {
        allOn ? next.remove(l.id) : next.add(l.id);
      }
      _selLayers = next;
      _hiddenSubs = {};
    });
  }

  bool _allOn(List<Layer> present) =>
      present.isNotEmpty && present.every((l) => _selLayers.contains(l.id));

  Future<void> _openPoint(MapPoint p) async {
    setState(() => _pointId = p.id);
    await showAppSheet<void>(context, (_) => _PointCard(data: _data, point: p));
    if (mounted && _pointId == p.id) setState(() => _pointId = null);
  }

  Future<void> _openList() async {
    final area = _area!;
    final chosen = await showAppSheet<MapPoint>(
      context,
      (context) => _PointList(
        data: _data,
        area: area,
        points: _shown,
        onPick: (p) => Navigator.pop(context, p),
      ),
    );
    if (chosen == null || !mounted) return;
    _focusPoint(chosen);
    await _openPoint(chosen);
  }

  Future<void> _openAreas() async {
    final picked = await showAppSheet<({String? id})>(
      context,
      (context) => _AreaList(
        data: _data,
        current: _areaId,
        onPick: (id) => Navigator.pop(context, (id: id)),
      ),
    );
    if (picked != null && mounted) _selectArea(picked.id);
  }

  // ---- תצוגה ----

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panel(context),
        // סעיף 5.5: המפה נוצרת רק כשיש למיכל גודל. בטלפון הפריים הראשון בלי גודל.
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => box.biggest.isEmpty
                ? const SizedBox.shrink()
                : _map(context, box.biggest),
          ),
        ),
      ],
    );
  }

  Widget _panel(BuildContext context) {
    final t = context.tokens;
    final area = _area;
    final hint = TextStyle(fontSize: 14, color: t.muted);
    final title = TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      color: t.ink,
    );

    final List<Widget> rows;
    if (area == null) {
      rows = [
        SizedBox(
          height: 38,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('כל האתר', style: title),
          ),
        ),
        ChipRow(
          children: [
            for (final a in _data.areas)
              AppChip(
                key: Key('area-chip-${a.id}'),
                text: a.name,
                selected: false,
                count: _nonZero(_areaPoints(a.id).length),
                onPressed: () => _selectArea(a.id),
              ),
          ],
        ),
        Text('לחצו על מבנה במפה או בחרו מערך', style: hint),
      ];
    } else {
      final layers = _layersIn(area.id);
      final shown = _shown;
      final selected = layers.where((l) => _selLayers.contains(l.id));
      final areaPoints = _areaPoints(area.id).toList();
      rows = [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 38),
          child: Row(
            spacing: 8,
            children: [
              Semantics(
                button: true,
                label: 'חזרה לכל האתר',
                child: GestureDetector(
                  key: const Key('back-to-site'),
                  onTap: () => _selectArea(null),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      spacing: 6,
                      children: [
                        LineIcon(
                          _chevronBack,
                          size: 16,
                          color: t.ink,
                          viewBox: 16,
                          strokeWidth: 2,
                        ),
                        Text(
                          'כל האתר',
                          style: TextStyle(fontSize: 14, color: t.ink),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Semantics(
                  button: true,
                  label: '${area.name}, מעבר למערך אחר',
                  child: GestureDetector(
                    key: const Key('area-switch'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _openAreas,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      // שם וחץ בשורת טקסט אחת: בטלפון צר השם מתקצר עם "…".
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: area.name),
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 6,
                                ),
                                child: LineIcon(
                                  _chevronDown,
                                  size: 16,
                                  color: t.muted,
                                  viewBox: 16,
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: title,
                      ),
                    ),
                  ),
                ),
              ),
              if (shown.isNotEmpty)
                GhostButton(
                  key: const Key('list-button'),
                  onPressed: _openList,
                  child: Text('רשימה · ${shown.length}'),
                ),
            ],
          ),
        ),
        if (layers.isNotEmpty)
          Semantics(
            label: 'בחירת שכבות',
            child: ChipRow(
              children: [
                AppChip(
                  key: const Key('all-chip'),
                  text: 'הכול',
                  selected: _allOn(layers),
                  onPressed: () => _toggleAll(layers),
                ),
                for (final l in layers)
                  AppChip(
                    key: Key('layer-chip-${l.id}'),
                    text: l.name,
                    dotColor: hexColor(l.color),
                    count: _nonZero(
                      areaPoints.where((p) => p.layerId == l.id).length,
                    ),
                    selected: _selLayers.contains(l.id),
                    onPressed: () => _toggleLayer(l),
                  ),
              ],
            ),
          ),
        for (final l in selected)
          if (subGroups(l, areaPoints).length >= 2)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SubChips(
                layer: l,
                points: areaPoints,
                hidden: _hiddenSubs,
                onToggle: (subs) => setState(
                  () => _hiddenSubs = toggleHidden(_hiddenSubs, subs),
                ),
              ),
            ),
        if (areaPoints.isEmpty)
          Text('עדיין לא הוגדרו נקודות במערך הזה', style: hint)
        else if (selected.isEmpty)
          Text('בחרו שכבה כדי להציג אותה על המפה', style: hint),
      ];
    }

    // שורות הצ'יפים נמתחות עד שולי הסרגל (`margin: 0 -12`), והשאר בתוך ריווח של 12.
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final r in rows)
            r is ChipRow || r is Semantics || r is Padding
                ? r
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: r,
                  ),
        ],
      ),
    );
  }

  static int? _nonZero(int n) => n == 0 ? null : n;

  Widget _map(BuildContext context, Size size) {
    _onResize(size);
    final area = _area;
    final poly = area?.poly;
    final polygons = <Polygon>[];
    if (area == null) {
      for (final a in _data.areas) {
        if (a.poly == null) continue;
        polygons.add(
          Polygon(
            points: a.poly!.map(_ll).toList(),
            color: AppTokens.signal.withValues(alpha: 0.12),
            borderColor: AppTokens.signal,
            borderStrokeWidth: 2,
          ),
        );
      }
    } else if (poly != null) {
      // המסכה נמשכת 2000 פיקסלים מעבר לתמונה, ומחשיכה גם את הרקע סביבה.
      final b = imageBounds(_site.width, _site.height, 2000);
      polygons
        ..add(
          Polygon(
            points: [b.northWest, b.northEast, b.southEast, b.southWest],
            holePointsList: [poly.map(_ll).toList()],
            color: _mask,
          ),
        )
        ..add(
          Polygon(
            points: poly.map(_ll).toList(),
            borderColor: AppTokens.signal,
            borderStrokeWidth: 3,
          ),
        );
    } else {
      // שטח חיצוני: המבנים בקו לבן מקווקו, ולחיצים למעבר למערך.
      for (final a in _data.areas) {
        if (a.poly == null) continue;
        polygons.add(
          Polygon(
            points: a.poly!.map(_ll).toList(),
            borderColor: Colors.white.withValues(alpha: 0.5),
            borderStrokeWidth: 1,
            pattern: StrokePattern.dashed(segments: const [4, 4]),
          ),
        );
      }
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: _options,
            children: [
              OverlayImageLayer(
                overlayImages: [
                  OverlayImage(
                    bounds: imageBounds(_site.width, _site.height),
                    imageProvider: AssetImage(_site.image),
                  ),
                ],
              ),
              PolygonLayer(simplificationTolerance: 0, polygons: polygons),
              MarkerLayer(
                markers: [
                  for (final p in _shown)
                    Marker(
                      point: _ll(p.xy),
                      width: 44,
                      height: 44,
                      child: GestureDetector(
                        key: Key('pin-${p.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openPoint(p),
                        child: Center(child: _pinOf(p)),
                      ),
                    ),
                ],
              ),
            ],
          ),
          MapControls(
            canZoomIn: _canZoomIn,
            canZoomOut: _canZoomOut,
            onFit: _fit,
            onZoomIn: () => _zoomBy(1),
            onZoomOut: () => _zoomBy(-1),
          ),
        ],
      ),
    );
  }

  Widget _pinOf(MapPoint p) {
    final m = markerOf(_data.layer(p.layerId), p.subId);
    return AppPin(
      color: m.color,
      icon: m.icon,
      fill: m.fill,
      selected: p.id == _pointId,
    );
  }
}

// ---- חלוניות ----

String _pointsCount(int n) => n == 1 ? 'נקודה אחת' : '$n נקודות';

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.title, this.lead);

  final String title;
  final String lead;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: t.ink,
            ),
          ),
          Text(lead, style: TextStyle(fontSize: 15, color: t.muted)),
        ],
      ),
    );
  }
}

/// `.entry`: כרטיס בשורה, עם סיכה, שם ושורת משנה.
class _Entry extends StatelessWidget {
  const _Entry({
    required this.title,
    this.subtitle,
    this.pin,
    this.current = false,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? pin;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(current ? 10.5 : 12),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(
              color: current ? t.ink : t.line,
              width: current ? 2.5 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 12,
            children: [
              ?pin,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: t.ink,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: t.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PointCard extends StatelessWidget {
  const _PointCard({required this.data, required this.point});

  final MapData data;
  final MapPoint point;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final layer = data.layer(point.layerId);
    final m = markerOf(layer, point.subId);
    final note = switch (point.status) {
      'demo' => 'נקודה לדוגמה. המיקום והפרטים יוחלפו במידע אמיתי מהקב"ט.',
      'partial' => 'המיקום אמיתי. הפרטים יושלמו לפי המידע מהקב"ט.',
      _ => null,
    };
    return Column(
      key: const Key('point-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            spacing: 12,
            children: [
              AppPin.card(color: m.color, icon: m.icon, fill: m.fill),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      point.name,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: t.ink,
                      ),
                    ),
                    Text(
                      '${m.subName ?? layer.name}, '
                      '${data.area(point.areaId)?.name ?? ''}',
                      style: TextStyle(fontSize: 14, color: t.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (note != null)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: t.demoNoteBg,
              borderRadius: BorderRadius.circular(8),
              border: const BorderDirectional(
                start: BorderSide(color: AppTokens.signal, width: 4),
              ),
            ),
            child: Text(note, style: TextStyle(fontSize: 14, color: t.ink)),
          ),
        if (point.desc.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(point.desc, style: TextStyle(color: t.ink)),
          ),
        if (point.details.isNotEmpty)
          Table(
            columnWidths: const {
              0: IntrinsicColumnWidth(),
              1: FlexColumnWidth(),
            },
            children: [
              for (final d in point.details)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: 16,
                        bottom: 8,
                      ),
                      child: Text(
                        d.k,
                        style: TextStyle(fontSize: 14, color: t.muted),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        d.v,
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: t.ink,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

class _PointList extends StatelessWidget {
  const _PointList({
    required this.data,
    required this.area,
    required this.points,
    required this.onPick,
  });

  final MapData data;
  final Area area;
  final List<MapPoint> points;
  final ValueChanged<MapPoint> onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final byLayer = <String, List<MapPoint>>{};
    for (final p in points) {
      (byLayer[p.layerId] ??= []).add(p);
    }
    return Column(
      key: const Key('point-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetTitle(
          area.name,
          '${_pointsCount(points.length)} בשכבות שנבחרו. '
          'לחיצה מראה את הנקודה במפה.',
        ),
        for (final e in byLayer.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              data.layer(e.key).name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.muted,
              ),
            ),
          ),
          for (final p in e.value)
            _Entry(
              title: p.name,
              subtitle: p.desc,
              pin: () {
                final m = markerOf(data.layer(p.layerId), p.subId);
                return AppPin.entry(color: m.color, icon: m.icon, fill: m.fill);
              }(),
              onTap: () => onPick(p),
            ),
        ],
      ],
    );
  }
}

class _AreaList extends StatelessWidget {
  const _AreaList({
    required this.data,
    required this.current,
    required this.onPick,
  });

  final MapData data;
  final String? current;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('area-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetTitle('מעבר למערך', 'השכבות שבחרתם נשמרות גם במערך הבא.'),
        _Entry(
          title: 'כל האתר',
          current: current == null,
          onTap: () => onPick(null),
        ),
        for (final a in data.areas)
          _Entry(
            title: a.name,
            subtitle: () {
              final n = data.points.where((p) => p.areaId == a.id).length;
              return n == 0 ? 'אין עדיין נקודות' : _pointsCount(n);
            }(),
            current: current == a.id,
            onTap: () => onPick(a.id),
          ),
      ],
    );
  }
}
