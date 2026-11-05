import 'package:latlong2/latlong.dart';

/// נקודה בפיקסלים על התמונה, מהפינה השמאלית העליונה (כמו `x`, `y` ב-`points`).
class XY {
  const XY(this.x, this.y);

  final num x;
  final num y;
}

/// `LatLngBounds` של flutter_map דוחה ערכים מעל ±90 ו-±180, והפיקסלים שלנו
/// גדולים מהם (עד 10000 לפי ה-Rules). `CrsSimple` מכפיל ב-256·2^זום, ולכן חלוקה
/// ב-256 נותנת בדיוק את הזום של Leaflet: בזום 0 פיקסל תמונה הוא פיקסל מסך.
const double coordScale = 256;

/// כמו `[H - y, x]` ב-Leaflet, עם חלוקה בקנה המידה.
LatLng xyToLatLng(XY p, num imageHeight) =>
    LatLng((imageHeight - p.y) / coordScale, p.x / coordScale);

/// ההמרה ההפוכה: עיגול לשלמים, וחיתוך לגבולות התמונה.
XY latLngToXY(LatLng l, num imageWidth, num imageHeight) => XY(
  (l.longitude * coordScale).round().clamp(0, imageWidth),
  (imageHeight - l.latitude * coordScale).round().clamp(0, imageHeight),
);

bool insidePolygon(XY p, List<XY> poly) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i];
    final b = poly[j];
    final crosses =
        (a.y > p.y) != (b.y > p.y) &&
        p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x;
    if (crosses) inside = !inside;
  }
  return inside;
}

/// עיגול כלפי מטה לכפולה של `zoomSnap: 0.25`, כמו ב-`fitBounds` של Leaflet.
double snapZoom(double zoom) => (zoom / 0.25).floorToDouble() * 0.25;

/// עיגול כלפי מעלה לכפולה של 0.25.
double snapZoomUp(double zoom) => (zoom / 0.25).ceilToDouble() * 0.25;

/// `_limitZoom` של Leaflet: עיגול לרבע הקרוב, ואז חיתוך לטווח.
double limitZoom(double zoom, double min, double max) =>
    ((zoom / 0.25).roundToDouble() * 0.25).clamp(min, max);
