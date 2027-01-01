# Firebase מקומי

הכול כאן רץ על המחשב, עם פרויקט דמה (`demo-nightguard`), בלי חשבון ובלי גישה לפרויקט האמיתי. לפיתוח רגיל לא צריך את זה: `flutter run` עובד מול השרת המדומה.

צריך Node, Java 21 ו-`firebase-tools` 15. פעם אחת: `npm ci` בתיקייה הזו.

| מה | פקודה (בתיקייה `firebase`) |
|---|---|
| בדיקות הכללים | `npm run test:rules` (כשהאמולטור כבוי) |
| הפעלת האמולטור | `npm run emulators` |
| משתמשי הבדיקה, המפה והברקודים | `npm run seed` (כשהאמולטור פועל; אחרי כל הפעלה שלו. מה שכבר קיים לא משתנה) |

האפליקציה מול האמולטור, מהתיקייה הראשית. הטלפון מחובר ב-USB:

```
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=NG_BACKEND=emulator
```

בדיקות החוזה: אותם תרחישים מול השרת המדומה (חלק מ-`flutter test`) ומול Firebase, בטלפון, אחרי `adb reverse` ו-`npm run seed`:

```
flutter test integration_test/firebase_test.dart
flutter test integration_test/offline_test.dart
```

הפרויקט האמיתי: מעתיקים את `firebase.local.example.json` ל-`firebase.local.json` (לא נכנס ל-Git), ממלאים, ומריצים `flutter run --dart-define-from-file=firebase.local.json`.

נתוני האתר ב-`seed/site_data.json` מיוצאים מ-`lib/features/map/mock_map_data.dart`, ולא עורכים אותם ביד. אחרי שינוי שם: `flutter test tool/export_seed.dart`.
