import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

// תמונת ה-QR להדפסה (FR-44.2): PNG לבן עם שוליים, הקוד, ומתחתיו שם הנקודה.

const _side = 1000.0;
const _margin = 80.0;
const _titleHeight = 180.0;

/// PNG של [data] עם [title] מתחת. רקע לבן, כדי שיודפס ויסרק בכל מדפסת.
Future<Uint8List> renderCodePng(String data, String title) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const width = _side + 2 * _margin;
  const height = width + _titleHeight;
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, width, height),
    Paint()..color = Colors.white,
  );
  final painter = QrPainter(
    data: data,
    version: QrVersions.auto,
    errorCorrectionLevel: QrErrorCorrectLevel.M,
    eyeStyle: const QrEyeStyle(
      eyeShape: QrEyeShape.square,
      color: Colors.black,
    ),
    dataModuleStyle: const QrDataModuleStyle(
      dataModuleShape: QrDataModuleShape.square,
      color: Colors.black,
    ),
    gapless: true,
  );
  canvas.save();
  canvas.translate(_margin, _margin);
  painter.paint(canvas, const Size(_side, _side));
  canvas.restore();
  final text = TextPainter(
    text: TextSpan(
      text: title,
      style: const TextStyle(
        fontSize: 72,
        fontWeight: FontWeight.w700,
        color: Colors.black,
      ),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
    maxLines: 2,
    ellipsis: '…',
  )..layout(maxWidth: width - 2 * _margin);
  text.paint(
    canvas,
    Offset((width - text.width) / 2, _side + 2 * _margin - 20),
  );
  final image = await recorder.endRecording().toImage(
    width.toInt(),
    height.toInt(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// שיתוף להדפסה: מי שמקבל את הקוד ומשתף אותו. בבדיקות מוחלף.
typedef ShareCode = Future<void> Function(String code, String title);

final shareCodeProvider = Provider<ShareCode>(
  (ref) => (code, title) async {
    final png = await renderCodePng(code, title);
    final dir = await getTemporaryDirectory();
    // שם הקובץ בלי תווים שמערכת הקבצים לא אוהבת.
    final safe = title.replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-');
    final file = File('${dir.path}/code-$safe.png');
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], title: title),
    );
  },
);
