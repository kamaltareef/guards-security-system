import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/map/map_camera.dart';
import 'package:guards_security_system/features/map/map_coords.dart';

void main() {
  test('limitZoom מעגל לרבע הקרוב ונחתך לטווח', () {
    expect(limitZoom(1.1, -2, 3), 1);
    expect(limitZoom(1.13, -2, 3), 1.25);
    expect(limitZoom(-2.6, -2, 3), -2);
    expect(limitZoom(3.4, -2, 3), 3);
  });

  group('ViscousBounds', () {
    // תמונה של 2000×2000 בזום 0, במסך של 400×400: המרכז מותר בין 200 ל-1800.
    final bounds = imageBounds(2000, 2000);
    MapCamera cameraAt(double x, double y) => MapCamera(
      crs: const CrsSimple(),
      center: xyToLatLng(XY(x, y), 2000),
      zoom: 0,
      rotation: 0,
      nonRotatedSize: const Size(400, 400),
    );
    double xOf(MapCamera c) => c.center.longitude * coordScale;

    test('hard עוצר בקצה', () {
      final b = ViscousBounds(bounds);
      expect(xOf(b.constrain(cameraAt(100, 1000))), closeTo(200, 0.01));
    });

    test('viscous: מחוץ לגבול זזים 20% מכל הגרירה, גם בצעדים קטנים', () {
      final b = ViscousBounds(bounds)..mode = BoundsMode.hard;
      var c = b.constrain(cameraAt(300, 1000));
      b.mode = BoundsMode.viscous;
      // עשרה צעדים של 30 שמאלה: 300 פיקסלים, מתוכם 200 מעבר לגבול.
      for (var i = 0; i < 10; i++) {
        c = b.constrain(cameraAt(xOf(c) - 30, 1000));
      }
      expect(xOf(c), closeTo(200 - 200 * 0.2, 0.1));
      // חזרה של אותה גרירה מחזירה בדיוק לנקודת ההתחלה.
      for (var i = 0; i < 10; i++) {
        c = b.constrain(cameraAt(xOf(c) + 30, 1000));
      }
      expect(xOf(c), closeTo(300, 0.1));
    });

    test('החלה שנייה לא משנה את המצלמה (assert של flutter_map)', () {
      final b = ViscousBounds(bounds)..mode = BoundsMode.viscous;
      final c = b.constrain(cameraAt(100, 1000));
      expect(identical(b.constrain(c), c), isTrue);
    });

    test('inside מחזיר את המרכז לתוך הגבולות', () {
      final b = ViscousBounds(bounds);
      expect(xOf(b.inside(cameraAt(150, 1000))), closeTo(200, 0.01));
    });
  });
}
