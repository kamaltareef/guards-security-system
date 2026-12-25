// מייצר את אייקוני האפליקציה מהלוגו (AppLogoPainter).
// הרצה: flutter test tool/render_app_icon.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/widgets/app_logo.dart';
import 'package:image/image.dart' as img;

const _android = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

/// צפיפויות של אנדרואיד: האייקון הרגיל 48dp, השכבה הקדמית 108dp.
const _densities = {
  'mdpi': 1.0,
  'hdpi': 1.5,
  'xhdpi': 2.0,
  'xxhdpi': 3.0,
  'xxxhdpi': 4.0,
};

Future<img.Image> _render(
  int px,
  void Function(Canvas canvas, double px) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), px.toDouble());
  final image = await recorder.endRecording().toImage(px, px);
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return img.Image.fromBytes(
    width: px,
    height: px,
    bytes: rgba!.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
}

void _write(String path, img.Image image) {
  File(path).writeAsBytesSync(img.encodePng(image));
}

void main() {
  testWidgets('app icon', (tester) async {
    await tester.runAsync(() async {
      // אנדרואיד ישן: ריבוע עם פינות מעוגלות ורקע שקוף מסביב.
      for (final MapEntry(key: d, value: s) in _densities.entries) {
        final px = (48 * s).round();
        _write(
          '$_android/mipmap-$d/ic_launcher.png',
          await _render(px, (c, p) {
            const AppLogoPainter().paint(c, Size.square(p));
          }),
        );
        // השכבה הקדמית של האייקון המתאים (Android 8+), וגם האייקון החד-צבעי
        // של Android 13: רק השקיפות שלה נחשבת. 108dp, והלוגו בגודל 72dp
        // במרכז, כך שהמגן כולו בתוך העיגול הבטוח של 66dp.
        final fg = (108 * s).round();
        _write(
          '$_android/mipmap-$d/ic_launcher_foreground.png',
          await _render(fg, (c, p) {
            final logo = p * 72 / 108;
            c.translate((p - logo) / 2, (p - logo) / 2);
            const AppLogoPainter(background: null).paint(c, Size.square(logo));
          }),
        );
      }

      // iOS: ריבוע מלא בלי שקיפות. המערכת מעגלת את הפינות לבד.
      final names = Directory(_ios)
          .listSync()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.endsWith('.png'));
      final pattern = RegExp(r'^Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$');
      for (final name in names) {
        final m = pattern.firstMatch(name)!;
        final px = (double.parse(m[1]!) * int.parse(m[2]!)).round();
        final image = await _render(px, (c, p) {
          const AppLogoPainter(radius: 0).paint(c, Size.square(p));
        });
        _write('$_ios/$name', image.convert(numChannels: 3));
      }
    });
  });
}
