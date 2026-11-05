import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'models.dart';

// `photos.ts` (סעיף 5.6 במפרט): דחיסה בטלפון לפני העלאה. כל תמונה נשמרת כמסמך
// ב-Firestore, שמוגבל ל-1MB (`reportPhotos` ב-`firestore.rules`).

const maxSide = 1280;
const jpegQualities = [70, 55, 40];
const maxPhotoBytes = 900 * 1024;

class PhotoFailure implements Exception {
  const PhotoFailure(this.reason);

  final String reason;

  @override
  String toString() => 'PhotoFailure($reason)';
}

/// מקטין כך שהצד הארוך יהיה עד [maxSide], ושומר JPEG באיכות 70, ואם יוצא מעל
/// [maxPhotoBytes] אז 55, ואז 40. אם גם זה גדול מדי, נכשל.
///
/// כמו ציור על canvas בדפדפן: הסיבוב של המצלמה (EXIF) מוחל על הפיקסלים, ושום
/// מידע נוסף מהקובץ (כמו מיקום) לא נשמר.
DraftPhoto compressPhotoBytes(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) throw const PhotoFailure('bad image');
  var image = img.bakeOrientation(decoded);
  final s = min(1.0, maxSide / max(image.width, image.height));
  if (s < 1) {
    image = img.copyResize(
      image,
      width: (image.width * s).round(),
      height: (image.height * s).round(),
      interpolation: img.Interpolation.average,
    );
  }
  image.exif = img.ExifData();
  for (final q in jpegQualities) {
    final jpg = img.encodeJpg(image, quality: q);
    if (jpg.length <= maxPhotoBytes) {
      return DraftPhoto(bytes: jpg, w: image.width, h: image.height);
    }
  }
  throw const PhotoFailure('compress failed');
}

/// [compressPhotoBytes] ב-isolate נפרד, כדי שהמסך לא ייתקע.
Future<DraftPhoto> compressPhoto(Uint8List input) =>
    Isolate.run(() => compressPhotoBytes(input));

/// מאיפה מגיעות התמונות. בבדיקות מחליפים במקור מדומה.
abstract interface class PhotoSource {
  /// תמונה אחת מהמצלמה, או `null` אם בוטל.
  Future<Uint8List?> camera();

  /// עד [limit] תמונות מהגלריה. ריק אם בוטל.
  Future<List<Uint8List>> gallery(int limit);
}

/// `image_picker`. הוא כבר מקטין בטלפון (מהיר), ואחר כך [compressPhoto] מסיים.
class DevicePhotoSource implements PhotoSource {
  final _picker = ImagePicker();

  // איכות גבוהה כאן, כדי שהדחיסה האמיתית תהיה אחת: זו של [compressPhoto].
  static const _side = maxSide * 1.0;
  static const _quality = 95;

  @override
  Future<Uint8List?> camera() async {
    final f = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: _side,
      maxHeight: _side,
      imageQuality: _quality,
      requestFullMetadata: false,
    );
    return f?.readAsBytes();
  }

  @override
  Future<List<Uint8List>> gallery(int limit) async {
    final files = limit == 1
        ? [
            ?await _picker.pickImage(
              source: ImageSource.gallery,
              maxWidth: _side,
              maxHeight: _side,
              imageQuality: _quality,
              requestFullMetadata: false,
            ),
          ]
        : await _picker.pickMultiImage(
            maxWidth: _side,
            maxHeight: _side,
            imageQuality: _quality,
            limit: limit,
            requestFullMetadata: false,
          );
    return [for (final f in files) await f.readAsBytes()];
  }
}

final photoSourceProvider = Provider<PhotoSource>((ref) => DevicePhotoSource());

/// הדחיסה. בבדיקות ווידג'ט מחליפים בגרסה שלא רצה ב-isolate.
final compressPhotoProvider = Provider<Future<DraftPhoto> Function(Uint8List)>(
  (ref) => compressPhoto,
);
