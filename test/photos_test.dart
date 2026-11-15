import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/reports/photos.dart';
import 'package:image/image.dart' as img;

/// רעש אקראי: הכי קשה לדחוס, כמו צילום עם הרבה פרטים.
img.Image _noise(int w, int h) {
  final r = Random(1);
  final image = img.Image(width: w, height: h);
  for (final p in image) {
    p
      ..r = r.nextInt(256)
      ..g = r.nextInt(256)
      ..b = r.nextInt(256);
  }
  return image;
}

void main() {
  test('a large photo shrinks to 1280 and under 900KB', () {
    final big = img.encodeJpg(_noise(2400, 1800), quality: 95);
    expect(big.length, greaterThan(maxPhotoBytes));
    final p = compressPhotoBytes(big);
    expect((p.w, p.h), (1280, 960));
    expect(p.bytes.length, lessThanOrEqualTo(maxPhotoBytes));
    final back = img.decodeJpg(p.bytes)!;
    expect((back.width, back.height), (1280, 960));
  });

  test('a small photo keeps its size', () {
    final small = img.encodePng(_noise(300, 200));
    final p = compressPhotoBytes(small);
    expect((p.w, p.h), (300, 200));
  });

  test('portrait photos are limited by the long side', () {
    final p = compressPhotoBytes(img.encodeJpg(_noise(900, 1600)));
    expect((p.w, p.h), (720, 1280));
  });

  test('the camera rotation is applied and the metadata is dropped', () {
    final image = _noise(400, 300)..exif.imageIfd.orientation = 6;
    image.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(32, 1);
    final p = compressPhotoBytes(img.encodeJpg(image));
    expect((p.w, p.h), (300, 400));
    final back = img.decodeJpg(p.bytes)!;
    expect(back.exif.imageIfd.orientation, isNull);
    expect(back.exif.gpsIfd.isEmpty, isTrue);
  });

  test('compressPhoto gives the same result from another isolate', () async {
    final input = img.encodePng(_noise(300, 200));
    final p = await compressPhoto(input);
    expect((p.w, p.h), (300, 200));
    expect(p.bytes, compressPhotoBytes(input).bytes);
    await expectLater(
      compressPhoto(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<PhotoFailure>()),
    );
  });

  test('empty and cut-off files fail instead of crashing', () {
    expect(
      () => compressPhotoBytes(Uint8List(0)),
      throwsA(isA<PhotoFailure>()),
    );
    final jpg = img.encodeJpg(_noise(300, 200));
    // קובץ שנקטע באמצע: או שנדחה, או שמה שנקרא נשמר. בלי חריגה אחרת.
    try {
      final p = compressPhotoBytes(Uint8List.sublistView(jpg, 0, 40));
      expect(p.bytes, isNotEmpty);
    } on PhotoFailure {
      // תקין.
    }
    expect('${const PhotoFailure('bad image')}', 'PhotoFailure(bad image)');
  });

  test('not an image fails', () {
    expect(
      () => compressPhotoBytes(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<PhotoFailure>()),
    );
  });
}
