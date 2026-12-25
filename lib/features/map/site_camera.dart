import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/tokens.dart';
import 'map_camera.dart';
import 'map_coords.dart';
import 'models.dart';

/// המצלמה של מפת האתר, משותפת ל-`MapView` ול-`PlaceOnMap`: גבולות עם
/// התנגדות, snap בסוף מחווה, אנימציות של הזום, ומצב כפתורי הזום.
mixin SiteCamera<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  final mapController = MapController();

  /// המפה מוכנה (`onMapReady`), ויש לה גודל.
  bool cameraReady = false;

  /// התמונה, וגבולות המצלמה לפיה.
  SiteMap get cameraSite;

  /// המערך שמתאימים אליו ב"התאמה למסך". `null` = כל האתר.
  Area? get fitArea;

  /// לחיצה על המפה (לא על סיכה).
  void onMapTap(TapPosition tap, LatLng latLng) {}

  /// הגבולות: ההתנגדות מתחילה [_edge] פיקסלים לפני קצה התמונה, והמצלמה לא
  /// עוברת את הקצה עצמו. כך לא רואים את רקע המפה מסביב לתמונה (בקשת המשתמש;
  /// במקור `maxBounds` של התמונה ועוד 200, ו-`minZoom` מתחת להתאמה לכל התמונה).
  late final _bounds = ViscousBounds(
    imageBounds(cameraSite.width, cameraSite.height, -_edge),
    limit: imageBounds(cameraSite.width, cameraSite.height),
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

  /// הזום הכי רחוק: הגבולות מכסים את כל המפה. תלוי בגודל המפה במסך.
  double get _minZoom =>
      cameraReady ? snapZoomUp(_bounds.coverZoomOf(mapController.camera)) : -8;

  static const _maxZoom = 3.0;

  /// אותו מופע בין בניות: MapOptions חדש נחשב שינוי אפשרויות.
  late final MapOptions mapOptions = MapOptions(
    crs: const CrsSimple(),
    backgroundColor: AppTokens.mapBackground,
    initialCenter: xyToLatLng(
      XY(
        (cameraSite.focus.x1 + cameraSite.focus.x2) / 2,
        (cameraSite.focus.y1 + cameraSite.focus.y2) / 2,
      ),
      cameraSite.height,
    ),
    initialZoom: 0,
    initialCameraFit: _fitFor(fitArea),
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
    onTap: onMapTap,
  );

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
    final camera = mapController.camera;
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
    final camera = mapController.camera;
    _animCenter = LatLngTween(begin: camera.center, end: center);
    _animZoom = Tween(begin: camera.zoom, end: zoom);
    _bounds.mode = free ? BoundsMode.free : BoundsMode.hard;
    _anim.forward(from: 0).whenCompleteOrCancel(() {
      if (_bounds.mode == BoundsMode.free) _bounds.mode = BoundsMode.hard;
    });
  }

  void _onAnimTick() {
    final t = Curves.easeOut.transform(_anim.value);
    mapController.move(_animCenter!.transform(t), _animZoom!.transform(t));
  }

  void stopCameraAnimation() {
    _anim.stop();
    _bounds.mode = BoundsMode.hard;
  }

  // מצב הכפתורים בגבולות הזום (`leaflet-disabled`).
  bool canZoomIn = true;
  bool canZoomOut = true;

  void _syncButtons(double zoom) {
    final canIn = zoom < _maxZoom;
    final canOut = zoom > _minZoom;
    if (canIn == canZoomIn && canOut == canZoomOut) return;
    setState(() {
      canZoomIn = canIn;
      canZoomOut = canOut;
    });
  }

  /// `fitTo`: מערך עם padding של 24, כל האתר (או שטח בלי פוליגון) אל `focus` עם 6.
  SnappedFit _fitFor(Area? area) {
    final poly = area?.poly;
    if (poly != null) {
      return SnappedFit(
        boundsOf(poly, cameraSite.height),
        24,
        minZoom: _minZoom,
      );
    }
    final f = cameraSite.focus;
    return SnappedFit(
      boundsOf([XY(f.x1, f.y1), XY(f.x2, f.y2)], cameraSite.height),
      6,
      minZoom: _minZoom,
    );
  }

  void _onMapReady() {
    cameraReady = true;
    // ההתאמה הראשונה נעשתה בלי `_minZoom`, כי עוד לא היה גודל.
    WidgetsBinding.instance.addPostFrameCallback((_) => fitCamera());
  }

  /// "התאמה למסך": מיד, בלי אנימציה.
  void fitCamera() {
    // נקרא גם מ-postFrameCallback: ייתכן שהמסך כבר נסגר.
    if (!mounted || !cameraReady) return;
    stopCameraAnimation();
    mapController.fitCamera(_fitFor(fitArea));
    _syncButtons(mapController.camera.zoom);
  }

  /// המפה גדלה או קטנה (למשל עוד שורת תתי-שכבה): הזום הכי רחוק משתנה.
  /// נקרא מה-`build` עם הגודל של המפה.
  void onMapResize(Size size) {
    if (size == _size) return;
    _size = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !cameraReady) return;
      _settle();
      _syncButtons(mapController.camera.zoom);
    });
  }

  /// `zoomIn` / `zoomOut`: צעד של 1, דרך `_limitZoom`, באנימציה סביב המרכז.
  void zoomBy(double delta) {
    if (!cameraReady) return;
    final camera = mapController.camera;
    final zoom = limitZoom(camera.zoom + delta, _minZoom, _maxZoom);
    if (zoom == camera.zoom) return;
    _animateTo(camera.center, zoom, free: false);
  }
}
