import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:latlong2/latlong.dart';

import 'map_coords.dart';

// ניסיון מפה (שלב 3 בחלק 10 במפרט): תמונה, פוליגון, סיכה וגרירה.
// ההתנהגות לפי PlaceOnMap בסעיף 5.9, והמפה לפי סעיף 5.5. הנתונים מדומים.

const _imageWidth = 1600;
const _imageHeight = 1200;
const _imageAsset = 'assets/mock/site-mock.jpg';

const _areaName = 'מבנה 1';
const _pointName = 'שער ניסיון';
const _area = [
  XY(290, 240),
  XY(710, 240),
  XY(710, 455),
  XY(630, 570),
  XY(290, 570),
];

const _layerColor = Color(0xFF2B74D0);
const _gateIcon =
    '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"><path d="M2.5 14V3M13.5 14V3M2.5 5h11M2.5 9h11M6 5v9M10 5v9"/></svg>';
const _fitIcon =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';

const _surface = Color(0xFF16222D);
const _ink = Color(0xFFE6EDF2);
const _muted = Color(0xFF91A2B1);
const _line = Color(0xFF2A3A47);
const _signal = Color(0xFFF2B705);
const _danger = Color(0xFFD93A3F);
const _mapBackground = Color(0xFF2B3238);
const _mask = Color(0x9E081018); // #081018 בשקיפות 62%

LatLng _toLatLng(XY p) => xyToLatLng(p, _imageHeight);

LatLngBounds _boundsOf(List<XY> points) =>
    LatLngBounds.fromPoints(points.map(_toLatLng).toList());

/// גבולות התמונה, עם [margin] פיקסלים נוספים מכל צד.
LatLngBounds _imageBounds([num margin = 0]) => _boundsOf([
  XY(-margin, -margin),
  XY(_imageWidth + margin, _imageHeight + margin),
]);

/// כמו `maxBounds` של Leaflet: בציר שהתמונה גדולה מהמסך לא יוצאים מהגבולות,
/// ובציר שהיא קטנה ממנו היא ממורכזת. `CameraConstraint.contain` לא מתאים,
/// כי הוא חוסם את המצלמה ברגע שהגבולות קטנים מהמסך.
class _MaxBounds extends CameraConstraint {
  const _MaxBounds(this.bounds);

  final LatLngBounds bounds;

  static double _limit(double center, double a, double b, double half) {
    final lo = math.min(a, b);
    final hi = math.max(a, b);
    if (hi - lo <= half * 2) return (lo + hi) / 2;
    return center.clamp(lo + half, hi - half);
  }

  @override
  MapCamera constrain(MapCamera camera) {
    final ne = camera.projectAtZoom(bounds.northEast);
    final sw = camera.projectAtZoom(bounds.southWest);
    final center = camera.projectAtZoom(camera.center);
    final limited = Offset(
      _limit(center.dx, sw.dx, ne.dx, camera.size.width / 2),
      _limit(center.dy, ne.dy, sw.dy, camera.size.height / 2),
    );
    // ההמרה הלוך ושוב מזיזה את המרכז בשגיאת עיגול. בלי הסף הזה, החלה שנייה של
    // המגבלה מחזירה מצלמה אחרת, וה-assert של flutter_map נופל.
    if ((limited - center).distance < 0.01) return camera;
    return camera.withPosition(
      center: camera.unprojectAtZoom(limited, camera.zoom),
    );
  }
}

/// `fitBounds` עם `zoomSnap: 0.25`.
class _SnappedFit extends CameraFit {
  const _SnappedFit(this.bounds, this.padding);

  final LatLngBounds bounds;
  final double padding;

  @override
  MapCamera fit(MapCamera camera) {
    final fitted = CameraFit.bounds(
      bounds: bounds,
      padding: EdgeInsets.all(padding),
      minZoom: -8, // ברירת המחדל 0 חוסמת תמונה רחבה מהמסך
    ).fit(camera);
    return fitted.withPosition(zoom: snapZoom(fitted.zoom));
  }
}

class MapTrialScreen extends StatefulWidget {
  const MapTrialScreen({super.key});

  @override
  State<MapTrialScreen> createState() => _MapTrialScreenState();
}

class _MapTrialScreenState extends State<MapTrialScreen> {
  final _controller = MapController();
  final _mapKey = GlobalKey();
  final _constraint = _MaxBounds(_imageBounds(200));
  final _areaFit = _SnappedFit(_boundsOf(_area), 24);

  late XY _pin = _boxCenter(_area);
  bool _moved = false;
  // FitBounds מחליף minZoom חסר ב-0, ואז פוליגון רחב מהמסך לא נכנס. הערך מתעדכן
  // אחרי ההתאמה הראשונה.
  double _minZoom = -8;
  Offset _grab = Offset.zero;
  int? _pinPointer;

  // אותו מופע בין בניות: MapOptions חדש נחשב שינוי אפשרויות, ומפעיל assert.
  late MapOptions _options = _buildOptions();

  MapOptions _buildOptions() => MapOptions(
    crs: const CrsSimple(),
    backgroundColor: _mapBackground,
    // ברירת המחדל (50, 0) מחוץ לגבולות, ו-onMapReady רץ לפני ההתאמה הראשונה.
    initialCenter: _toLatLng(_boxCenter(_area)),
    initialZoom: 0,
    initialCameraFit: _areaFit,
    cameraConstraint: _constraint,
    minZoom: _minZoom,
    maxZoom: 3,
    interactionOptions: const InteractionOptions(
      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
    ),
    onMapReady: _updateMinZoom,
    onTap: _onMapTap,
  );

  void _onMapTap(TapPosition _, LatLng latLng) => _setPin(latLng);

  static XY _boxCenter(List<XY> poly) {
    final xs = poly.map((p) => p.x);
    final ys = poly.map((p) => p.y);
    return XY(
      (xs.reduce(math.min) + xs.reduce(math.max)) ~/ 2,
      (ys.reduce(math.min) + ys.reduce(math.max)) ~/ 2,
    );
  }

  void _setPin(LatLng l) {
    setState(() {
      _pin = latLngToXY(l, _imageWidth, _imageHeight);
      _moved = true;
    });
  }

  /// `minZoom` = הקטן מבין התאמת כל התמונה והתאמת המערך, פחות 0.5.
  void _updateMinZoom() {
    final camera = _controller.camera;
    final whole = _SnappedFit(_imageBounds(), 0).fit(camera).zoom;
    final fitted = _areaFit.fit(camera).zoom;
    final minZoom = math.min(whole, fitted) - 0.5;
    if (minZoom == _minZoom) return;
    setState(() {
      _minZoom = minZoom;
      _options = _buildOptions();
    });
  }

  void _fit() {
    _controller.fitCamera(_areaFit);
    _updateMinZoom();
  }

  void _zoomBy(double delta) {
    final camera = _controller.camera;
    _controller.move(camera.center, camera.zoom + delta);
  }

  Offset _toMapLocal(Offset global) =>
      (_mapKey.currentContext!.findRenderObject()! as RenderBox).globalToLocal(
        global,
      );

  static final Map<Type, GestureRecognizerFactory> _claimTouch = {
    EagerGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
  };

  void _onPinDown(PointerDownEvent event) {
    final center = _controller.camera.latLngToScreenOffset(_toLatLng(_pin));
    _grab = center - _toMapLocal(event.position);
    _pinPointer = event.pointer;
  }

  void _onPinMove(PointerMoveEvent event) {
    if (event.pointer != _pinPointer) return;
    final local = _toMapLocal(event.position) + _grab;
    _setPin(_controller.camera.screenOffsetToLatLng(local));
  }

  @override
  Widget build(BuildContext context) {
    final outside = !insidePolygon(_pin, _area);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _surface,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _panel(outside),
              // סעיף 5.5: המפה נוצרת רק כשיש למיכל גודל. בטלפון הפריים הראשון בלי גודל.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) =>
                      box.biggest.isEmpty ? const SizedBox.shrink() : _map(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _panel(bool outside) {
    final String hint;
    if (outside) {
      hint = 'הסימון מחוץ למערך. אפשר לשמור, אבל כדאי לבדוק.';
    } else if (_moved) {
      hint = 'אפשר להמשיך לדייק, ואז לשמור.';
    } else {
      hint = 'לחצו במפה במקום הנכון, או גררו את הסימון.';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '$_pointName · $_areaName',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                'x ${_pin.x}, y ${_pin.y}',
                key: const Key('pin-position'),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 14,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hint,
            style: TextStyle(color: outside ? _danger : _muted, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _map() {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          FlutterMap(
            key: _mapKey,
            mapController: _controller,
            options: _options,
            children: [
              OverlayImageLayer(
                overlayImages: [
                  OverlayImage(
                    bounds: _imageBounds(),
                    imageProvider: const AssetImage(_imageAsset),
                  ),
                ],
              ),
              PolygonLayer(
                simplificationTolerance: 0,
                polygons: [
                  Polygon(
                    points: _maskOuter,
                    holePointsList: [_area.map(_toLatLng).toList()],
                    color: _mask,
                  ),
                  Polygon(
                    points: _area.map(_toLatLng).toList(),
                    borderColor: _signal,
                    borderStrokeWidth: 3,
                  ),
                ],
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _toLatLng(_pin),
                    width: 56,
                    height: 56,
                    // ה-recognizers של המפה מנצחים pan רגיל: הסף שלהם קטן יותר.
                    // לכן הסיכה תופסת את המגע מיד בנגיעה, והמיקום נקרא מ-Listener.
                    child: Listener(
                      key: const Key('trial-pin'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _onPinDown,
                      onPointerMove: _onPinMove,
                      child: RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        gestures: _claimTouch,
                        child: const Center(child: _SelectedPin()),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            left: 10,
            bottom: 10,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapButton(
                  tooltip: 'התאמה למסך',
                  onPressed: _fit,
                  child: SvgPicture.string(_fitIcon, width: 16, height: 16),
                ),
                const SizedBox(height: 10),
                _MapButton(
                  tooltip: 'הגדלה',
                  onPressed: () => _zoomBy(1),
                  child: const Text('+', style: _zoomGlyph),
                ),
                _MapButton(
                  tooltip: 'הקטנה',
                  onPressed: () => _zoomBy(-1),
                  child: const Text('−', style: _zoomGlyph),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static final List<LatLng> _maskOuter = () {
    final b = _imageBounds(5000);
    return [b.northWest, b.northEast, b.southEast, b.southWest];
  }();

  static const _zoomGlyph = TextStyle(
    color: Colors.black,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1,
  );
}

/// `.pin.sel`: סיכה 30×30 עם מסגרת לבנה, וקו מיתאר `signal` 3 במרחק 2.
class _SelectedPin extends StatelessWidget {
  const _SelectedPin();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: _signal, width: 3),
      ),
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _layerColor,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x73000000),
              offset: Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
        child: SvgPicture.string(_gateIcon, width: 16, height: 16),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(width: 34, height: 34, child: Center(child: child)),
        ),
      ),
    );
  }
}
