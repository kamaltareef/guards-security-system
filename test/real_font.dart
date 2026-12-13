import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// טוען את Rubik, הגופן של האפליקציה. בלי זה הבדיקות משתמשות בגופן שבו כל
/// אות היא ריבוע מלא, והטקסט רחב בהרבה מבטלפון: בדיקת חריגה מהמסך עם גופן
/// מוגדל צריכה את הגופן האמיתי. נטען פעם אחת לכל קובץ (`setUpAll`).
void useRealFont() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Rubik')
      ..addFont(rootBundle.load('assets/fonts/Rubik[wght].ttf'));
    await loader.load();
  });
}
