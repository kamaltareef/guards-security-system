import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'map_coords.dart';

// כלי מצלמה משותפים למפה ולמיקום נקודה.

LatLngBounds boundsOf(List<XY> points, num imageHeight) =>
    LatLngBounds.fromPoints(
      points.map((p) => xyToLatLng(p, imageHeight)).toList(),
    );

/// גבולות התמונה, עם [margin] פיקסלים נוספים מכל צד.
LatLngBounds imageBounds(num width, num height, [num margin = 0]) => boundsOf([
  XY(-margin, -margin),
  XY(width + margin, height + margin),
], height);

/// כמו `maxBounds` של Leaflet: בציר שהתמונה גדולה מהמסך לא יוצאים מהגבולות,
/// ובציר שהיא קטנה ממנו היא ממורכזת. `CameraConstraint.contain` לא מתאים,
/// כי הוא חוסם את המצלמה ברגע שהגבולות קטנים מהמסך.
class MaxBounds extends CameraConstraint {
  const MaxBounds(this.bounds);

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

enum BoundsMode {
  /// כמו [MaxBounds].
  hard,

  /// בזמן גרירה או צביטה: `maxBoundsViscosity: 0.8`.
  viscous,

  /// בזמן האנימציה שמחזירה את המפה פנימה.
  free,
}

/// `maxBounds` עם `maxBoundsViscosity`. ב-Leaflet ההתנגדות מחושבת על כל
/// הגרירה מתחילתה, ו-flutter_map מזיז את המצלמה בצעדים קטנים מהמיקום המוגבל.
/// לכן שומרים את המרכז "בלי מגבלה" ומוסיפים לו כל צעד.
///
/// עם [limit] (גבול רחב יותר, למשל קצה התמונה) המצלמה לא עוברת אותו בשום מצב,
/// גם לא בהתנגדות, בצביטה ובאנימציה שחוזרת פנימה: הזום לא יורד מתחת לזום שבו
/// [limit] מכסה את כל המסך, והמרכז נשאר כך שהמסך כולו בתוכו.
class ViscousBounds extends CameraConstraint {
  ViscousBounds(LatLngBounds bounds, {LatLngBounds? limit})
    : _hard = MaxBounds(bounds),
      _limit = limit == null ? null : MaxBounds(limit);

  static const viscosity = 0.8;

  final MaxBounds _hard;
  final MaxBounds? _limit;
  final _state = _ViscousState();

  BoundsMode get mode => _state.mode;
  set mode(BoundsMode mode) => _state.mode = mode;

  /// המצלמה עם המרכז בתוך הגבולות, כמו `_panInsideMaxBounds`.
  MapCamera inside(MapCamera camera) => _hard.constrain(_inLimit(camera));

  /// הזום שבו הגבולות מכסים את כל המסך. מתחת לו רואים מה שמסביב להם.
  double coverZoomOf(MapCamera camera) {
    final (w, h) = _sizeAtZoom0(camera, _hard.bounds);
    return coverZoom(camera.size, w, h);
  }

  MapCamera _inLimit(MapCamera camera) {
    final limit = _limit;
    if (limit == null || camera.size.isEmpty) return camera;
    final (w, h) = _sizeAtZoom0(camera, limit.bounds);
    final min = coverZoom(camera.size, w, h);
    final zoomed = camera.zoom < min ? camera.withPosition(zoom: min) : camera;
    return limit.constrain(zoomed);
  }

  static (double, double) _sizeAtZoom0(MapCamera camera, LatLngBounds b) {
    final size =
        camera.projectAtZoom(b.southEast, 0) -
        camera.projectAtZoom(b.northWest, 0);
    return (size.dx.abs(), size.dy.abs());
  }

  @override
  MapCamera constrain(MapCamera camera) {
    camera = _inLimit(camera);
    final s = _state;
    switch (s.mode) {
      case BoundsMode.free:
        s.raw = s.last = camera.center;
        return camera;
      case BoundsMode.hard:
        final out = _inLimit(_hard.constrain(camera));
        s.raw = s.last = out.center;
        return out;
      case BoundsMode.viscous:
        final zoom = camera.zoom;
        final incoming = camera.projectAtZoom(camera.center, zoom);
        final raw =
            camera.projectAtZoom(s.raw ?? camera.center, zoom) +
            incoming -
            camera.projectAtZoom(s.last ?? camera.center, zoom);
        final ne = camera.projectAtZoom(_hard.bounds.northEast, zoom);
        final sw = camera.projectAtZoom(_hard.bounds.southWest, zoom);
        var limited = Offset(
          _viscous(raw.dx, sw.dx, ne.dx, camera.size.width / 2),
          _viscous(raw.dy, ne.dy, sw.dy, camera.size.height / 2),
        );
        if (_limit case final limit?) {
          final lne = camera.projectAtZoom(limit.bounds.northEast, zoom);
          final lsw = camera.projectAtZoom(limit.bounds.southWest, zoom);
          limited = Offset(
            MaxBounds._limit(limited.dx, lsw.dx, lne.dx, camera.size.width / 2),
            MaxBounds._limit(
              limited.dy,
              lne.dy,
              lsw.dy,
              camera.size.height / 2,
            ),
          );
        }
        s.raw = camera.unprojectAtZoom(raw, zoom);
        if ((limited - incoming).distance < 0.01) {
          s.last = camera.center;
          return camera;
        }
        final out = camera.withPosition(
          center: camera.unprojectAtZoom(limited, zoom),
        );
        s.last = out.center;
        return out;
    }
  }

  /// `_viscousLimit` של Leaflet: מחוץ לטווח זזים רק 20% מהגרירה.
  static double _viscous(double v, double a, double b, double half) {
    var lo = math.min(a, b) + half;
    var hi = math.max(a, b) - half;
    if (lo > hi) lo = hi = (lo + hi) / 2;
    if (v < lo) return lo + (v - lo) * (1 - viscosity);
    if (v > hi) return hi + (v - hi) * (1 - viscosity);
    return v;
  }
}

class _ViscousState {
  BoundsMode mode = BoundsMode.hard;
  LatLng? raw;
  LatLng? last;
}

/// `fitBounds` עם `zoomSnap: 0.25`, ולא מתחת ל-[minZoom].
class SnappedFit extends CameraFit {
  const SnappedFit(this.bounds, this.padding, {this.minZoom = -8});

  final LatLngBounds bounds;
  final double padding;

  /// ברירת המחדל של flutter_map היא 0, והיא חוסמת תמונה רחבה מהמסך.
  final double minZoom;

  @override
  MapCamera fit(MapCamera camera) {
    final fitted = CameraFit.bounds(
      bounds: bounds,
      padding: EdgeInsets.all(padding),
      minZoom: -8,
    ).fit(camera);
    return fitted.withPosition(zoom: math.max(snapZoom(fitted.zoom), minZoom));
  }
}

/// הזום שבו מלבן של [width]×[height] פיקסלים מכסה את כל [size], בלי שוליים.
/// ב-`CrsSimple` עם החלוקה ב-256, בזום 0 פיקסל תמונה הוא פיקסל מסך.
double coverZoom(Size size, num width, num height) =>
    math.log(math.max(size.width / width, size.height / height)) / math.ln2;

/// `minZoom` = הקטן מבין התאמת כל התמונה והזום הנוכחי, פחות 0.5.
double minZoomFor(MapCamera camera, num width, num height) {
  final whole = SnappedFit(imageBounds(width, height), 0).fit(camera).zoom;
  return math.min(whole, camera.zoom) - 0.5;
}
