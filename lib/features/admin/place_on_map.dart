import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/pin.dart';
import '../map/map_camera.dart';
import '../map/map_controls.dart';
import '../map/map_coords.dart';
import '../map/models.dart';
import '../map/site_camera.dart';
import 'point_draft.dart';
import 'point_form.dart';

// מיקום ידני של נקודה על מפת המערך (`PlaceOnMap.tsx` בסעיף 5.9, ותשובה 8
// בהשלמות). גוררים את הסימון או לוחצים במפה.

const _mask = Color(0x9E081018); // #081018 בשקיפות 62%

class PlaceOnMap extends StatefulWidget {
  const PlaceOnMap({
    super.key,
    required this.data,
    required this.image,
    required this.layer,
    required this.draft,
    required this.point,
    required this.status,
    required this.onBack,
    required this.onSave,
  });

  final MapData data;

  /// התמונה, או הטעינה שלה. בלי תמונה אין על מה למקם.
  final AsyncValue<ImageProvider> image;
  final Layer layer;
  final PointDraft draft;
  final MapPoint? point;
  final ValueListenable<FormStatus> status;

  /// "חזרה לטופס", עם המיקום שנבחר (אם נבחר), כדי לשמור אותו בטיוטה (פער 6).
  final ValueChanged<Placed?> onBack;
  final ValueChanged<Placed> onSave;

  @override
  State<PlaceOnMap> createState() => _PlaceOnMapState();
}

class _PlaceOnMapState extends State<PlaceOnMap>
    with SingleTickerProviderStateMixin, SiteCamera {
  final _mapKey = GlobalKey();

  late final Area _area = widget.data.area(widget.draft.areaId)!;
  late final _start = startPosition(_site, _area, widget.draft, widget.point);

  /// המיקום שנבחר. מתעדכן רק בשחרור הגרירה או בלחיצה (`dragend`).
  late XY _pos = _start.pos;
  late bool _moved = _start.moved;

  /// בזמן גרירה: איפה הסימון מצויר.
  XY? _dragging;
  Offset _grab = Offset.zero;
  int? _pinPointer;

  SiteMap get _site => widget.data.site;

  LatLng _ll(XY p) => xyToLatLng(p, _site.height);

  @override
  SiteMap get cameraSite => _site;

  @override
  Area? get fitArea => _area;

  /// לחיצה בכל מקום במפה, גם על נקודה דהויה, מעבירה את הסימון לשם.
  @override
  void onMapTap(TapPosition tap, LatLng latLng) => _commit(latLng);

  void _commit(LatLng l) {
    setState(() {
      _pos = latLngToXY(l, _site.width, _site.height);
      _moved = true;
      _dragging = null;
    });
  }

  Placed get _placed =>
      (x: _pos.x.round(), y: _pos.y.round(), areaId: _area.id);

  Offset _toMapLocal(Offset global) =>
      (_mapKey.currentContext!.findRenderObject()! as RenderBox).globalToLocal(
        global,
      );

  // ה-recognizers של המפה מנצחים pan רגיל: הסף שלהם קטן יותר. לכן הסימון
  // תופס את המגע מיד בנגיעה, והמיקום נקרא מ-Listener.
  static final Map<Type, GestureRecognizerFactory> _claimTouch = {
    EagerGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
  };

  void _onPinDown(PointerDownEvent event) {
    final center = mapController.camera.latLngToScreenOffset(_ll(_pos));
    _grab = center - _toMapLocal(event.position);
    _pinPointer = event.pointer;
  }

  LatLng _pinAt(PointerEvent event) => mapController.camera
      .screenOffsetToLatLng(_toMapLocal(event.position) + _grab);

  void _onPinMove(PointerMoveEvent event) {
    if (event.pointer != _pinPointer) return;
    setState(
      () => _dragging = latLngToXY(_pinAt(event), _site.width, _site.height),
    );
  }

  void _onPinUp(PointerEvent event) {
    if (event.pointer != _pinPointer) return;
    _pinPointer = null;
    if (_dragging != null) _commit(_pinAt(event));
  }

  @override
  Widget build(BuildContext context) {
    final poly = _area.poly;
    final outside = poly != null && !insidePolygon(_pos, poly);
    final needs = needsMove(
      moved: _moved,
      point: widget.point,
      areaId: _area.id,
    );
    final image = widget.image.value;
    // כמו במקור: בלי התמונה אין מפה, והשורה מסבירה למה.
    final hint = image == null && widget.image.hasError
        ? (text: 'לא הצלחנו לטעון את המפה.', danger: true)
        : placeHint(needsMove: needs, outside: outside);
    return ColoredBox(
      key: const Key('place-on-map'),
      color: context.tokens.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panel(context, hint),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => box.biggest.isEmpty || image == null
                  ? const SizedBox.shrink()
                  : _map(box.biggest, image),
            ),
          ),
          _actions(context, needs),
        ],
      ),
    );
  }

  Widget _panel(BuildContext context, ({String text, bool danger}) hint) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '${widget.draft.name.trim()} · ${_area.name}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: t.ink,
                ),
              ),
            ),
          ),
          Text(
            hint.text,
            key: const Key('place-hint'),
            style: TextStyle(
              fontSize: 14,
              color: hint.danger ? AppTokens.danger : t.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context, bool needs) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.line)),
      ),
      child: ValueListenableBuilder(
        valueListenable: widget.status,
        builder: (context, status, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (status.err.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    status.err,
                    key: const Key('place-error'),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppTokens.danger,
                    ),
                  ),
                ),
              ),
            // `.place-buttons`: `1fr 1.4fr`.
            Row(
              spacing: 8,
              children: [
                Expanded(
                  flex: 10,
                  child: SecondaryButton(
                    key: const Key('place-back'),
                    text: 'חזרה לטופס',
                    onPressed: status.busy
                        ? null
                        : () => widget.onBack(_moved ? _placed : null),
                  ),
                ),
                Expanded(
                  flex: 14,
                  child: PrimaryButton(
                    key: const Key('place-save'),
                    text: status.busy ? 'שומר…' : 'שמירה',
                    onPressed: status.busy || needs
                        ? null
                        : () => widget.onSave(_placed),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _map(Size size, ImageProvider image) {
    onMapResize(size);
    final data = widget.data;
    final poly = _area.poly;
    final polygons = <Polygon>[];
    if (poly != null) {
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
    }
    final m = markerOf(widget.layer, widget.draft.subId);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          FlutterMap(
            key: _mapKey,
            mapController: mapController,
            options: mapOptions,
            children: [
              OverlayImageLayer(
                overlayImages: [
                  OverlayImage(
                    bounds: imageBounds(_site.width, _site.height),
                    imageProvider: image,
                  ),
                ],
              ),
              PolygonLayer(simplificationTolerance: 0, polygons: polygons),
              // מה שכבר קיים במערך, דהוי ולא לחיץ: לחיצה עליו עוברת למפה.
              MarkerLayer(
                markers: [
                  for (final p in data.points)
                    if (p.areaId == _area.id && p.id != widget.point?.id)
                      Marker(
                        point: _ll(p.xy),
                        width: 30,
                        height: 30,
                        child: IgnorePointer(
                          key: Key('faint-${p.id}'),
                          child: _faint(p),
                        ),
                      ),
                ],
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _ll(_dragging ?? _pos),
                    width: 56,
                    height: 56,
                    child: Semantics(
                      label: widget.draft.name,
                      child: Listener(
                        key: const Key('place-pin'),
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _onPinDown,
                        onPointerMove: _onPinMove,
                        onPointerUp: _onPinUp,
                        onPointerCancel: _onPinUp,
                        child: RawGestureDetector(
                          behavior: HitTestBehavior.opaque,
                          gestures: _claimTouch,
                          child: Center(
                            child: AppPin(
                              color: m.color,
                              icon: m.icon,
                              fill: m.fill,
                              selected: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          MapControls(
            canZoomIn: canZoomIn,
            canZoomOut: canZoomOut,
            onZoomIn: () => zoomBy(1),
            onZoomOut: () => zoomBy(-1),
          ),
        ],
      ),
    );
  }

  Widget _faint(MapPoint p) {
    final layer = widget.data.layers.where((l) => l.id == p.layerId);
    if (layer.isEmpty) return const SizedBox.shrink();
    final o = markerOf(layer.first, p.subId);
    return AppPin(color: o.color, icon: o.icon, fill: o.fill, faint: true);
  }
}
