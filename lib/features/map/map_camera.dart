import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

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

/// `fitBounds` עם `zoomSnap: 0.25`.
class SnappedFit extends CameraFit {
  const SnappedFit(this.bounds, this.padding);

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

/// `minZoom` = הקטן מבין התאמת כל התמונה והזום הנוכחי, פחות 0.5.
double minZoomFor(MapCamera camera, num width, num height) {
  final whole = SnappedFit(imageBounds(width, height), 0).fit(camera).zoom;
  return math.min(whole, camera.zoom) - 0.5;
}
