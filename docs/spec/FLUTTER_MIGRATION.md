<div dir="rtl">

# מפרט להסבת מערכת השומרים ל-Flutter

**מטרת המסמך:** לתאר את המערכת הקיימת במלואה, כך שאפשר יהיה לכתוב אותה מחדש ב-Flutter בלי לחשוב מחדש על הרעיון ובלי לחזור לשאול איך משהו עובד.
הוא מתעד כל קומפוננטה: מה היא מכילה, מה היא עושה, עם מי היא מדברת במערכת, ואיך היא מתחברת למשאבים חיצוניים. בנוסף הוא מתעד את העיצוב המדויק.

**תמונת מצב:** פרויקט ה-Web (`packing-house-security-system`), commit `c8304b8`. כל נתיב במסמך (`src/...`, `scripts/...`, `public/...`) מתייחס לפרויקט ה-Web. אם הקוד שם השתנה אחרי זה, הקוד קובע.

**סימוני מהימנות במסמך:**
- ✅ **עובדה:** נקרא ישירות מהקוד. הנספחים ב[חלק 11](#11-נספחים) נוצרו אוטומטית מהקבצים.
- 🧪 **אומת בהרצה:** הורץ באפליקציה מול האמולטורים.
- 💡 **הצעה:** מיפוי ל-Flutter. לא הורץ, וחלק מהחבילות צריך לאמת בניסיון קטן לפני שמסתמכים עליהן.

**בכוונה לא נמצאים כאן:** הקואורדינטות של המבנים והשערים. הן נתונים ולא קוד. אפליקציית Flutter קוראת אותן מ-Firestore, ולכן לא צריך לכתוב אותן בקוד שלה. בפרויקט הזה הן נתונים מדומים, עם תמונת מפה מדומה.

## תוכן עניינים

1. [תמונה כללית](#1-תמונה-כללית)
2. [מפת הקומפוננטות והקשרים ביניהן](#2-מפת-הקומפוננטות-והקשרים-ביניהן)
3. [משאבים חיצוניים](#3-משאבים-חיצוניים)
4. [מודל הנתונים והרשאות](#4-מודל-הנתונים-והרשאות)
5. [הקומפוננטות, אחת אחת](#5-הקומפוננטות-אחת-אחת)
6. [זרימות מקצה לקצה](#6-זרימות-מקצה-לקצה)
7. [העיצוב המדויק](#7-העיצוב-המדויק)
8. [מיפוי ל-Flutter](#8-מיפוי-ל-flutter)
9. [תקלות ידועות במערכת הנוכחית](#9-תקלות-ידועות-במערכת-הנוכחית)
10. [סדר עבודה ובדיקת שוויון](#10-סדר-עבודה-ובדיקת-שוויון)
11. [נספחים](#11-נספחים)

---

## 1. תמונה כללית

### מה המערכת עושה

אפליקציית טלפון בעברית (RTL) לשומרים ולקב"ט של בית אריזה, שמשמשת גם בלילה.

| יכולת | מי משתמש | תיאור קצר |
|---|---|---|
| מפה | כולם | צילום אווירי של האתר. בוחרים מערך ושכבות, ולחיצה על נקודה פותחת כרטיס |
| דיווחים | כולם | טופס אחד עם 5 סוגים, תמונות ועבודה בלי קליטה |
| יומן משמרת | כולם | יומן משותף לפי לילות, עם לוח שבועי וסינון |
| צ'ק ליסט | כולם; הקב"ט גם עורך | משימות הלילה ומי ביצע אותן |
| שכבות | קב"ט | הוספה, עריכה ומחיקה של נקודות, ומיקום ידני במפה |
| שומרים | קב"ט | רישום, עריכה והשבתה של משתמשים, ויומן שינויים |

**המערכת לא שולטת בשום ציוד בשטח.** היא מציגה מידע ומקבלת דיווחים בלבד.

### תפקידים

| תפקיד | ערך ב-DB | שם בממשק | לשוניות |
|---|---|---|---|
| שומר | `guard` | שומר | מפה, דיווח, יומן משמרת, צ'ק ליסט |
| קב"ט | `officer` | קב"ט | כל הנ"ל, ועוד שכבות ושומרים |

### ארכיטקטורה

אין שרת משלנו. האפליקציה מדברת ישירות עם Firebase, וההרשאות נאכפות ב-Security Rules. התוכנית היא Spark החינמית, ולכן אין Cloud Functions ואין Storage. תמונות נשמרות כמסמכי Firestore.

```mermaid
flowchart TB
  subgraph phone["טלפון: אפליקציה"]
    UI["מסכים (features/*)"]
    DATA["שכבת נתונים (data.ts, api.ts, session.ts)"]
    OUTBOX["תור דיווחים (outbox.ts)"]
    IDB[("IndexedDB: pkh-outbox")]
    CACHE[("מטמון Firestore")]
    LS[("localStorage / sessionStorage")]
    UI --> DATA
    UI --> OUTBOX
    DATA --> CACHE
    OUTBOX --> IDB
    UI --> LS
  end
  subgraph fb["Firebase, אזור me-west1"]
    AUTH["Authentication"]
    FS[("Firestore + Rules")]
    HOST["Hosting: רק לגרסת ה-Web"]
  end
  DATA --> AUTH
  DATA --> FS
  OUTBOX --> FS
  CACHE <--> FS
  SCRIPTS["סקריפטי Node (scripts/*)"] -->|Admin SDK| FS
  SCRIPTS -->|Admin SDK| AUTH
```

### טכנולוגיות נוכחיות

| שכבה | נוכחי | גרסה ב-`package.json` |
|---|---|---|
| ממשק | React + TypeScript | react `^19.3.0` |
| בנייה | Vite | `^8.3.3` |
| מפה | Leaflet ב-`CRS.Simple` | `^1.9.4` |
| Backend | Firebase JS SDK | `^12.19.0` |
| תור מקומי | idb-keyval | `^6.3.0` |
| התקנה ואופליין | vite-plugin-pwa | `^2.0.0` |
| סקריפטים | firebase-admin, firebase-tools | `^14.5.0`, `^15.32.1` |

---

## 2. מפת הקומפוננטות והקשרים ביניהן

### עץ המסכים

```mermaid
flowchart TD
  main["main.tsx"] --> App
  main -.טוען בהפעלה.-> pwa["pwa.ts"]
  App --> Toaster
  App -->|loading| Splash["splash"]
  App -->|signedOut| Login
  App -->|ready| Shell
  Shell --> PwaControls
  Shell --> ThemeToggle
  Shell --> EB["ErrorBoundary (לכל מסך)"]
  EB --> MapView --> SiteMapView
  EB --> ReportView
  EB --> LogView --> ReportCard
  EB --> ChecklistView --> TemplateEditor
  EB --> RecordsView --> Records
  EB --> UsersView
  Records --> PointForm
  Records --> PlaceOnMap
  UsersView --> AddUserForm
  UsersView --> UserCard
  SiteMapView --> SubChips
  Records --> SubChips
  ReportCard --> PhotoViewer
```

**חשוב:** `Shell` מרנדר את **כל** המסכים כל הזמן, ומסתיר את הלא-פעילים ב-`display:none`. לכן המצב של כל מסך נשמר במעבר בין לשוניות (טיוטת דיווח, סינון, מערך שנבחר), והמאזינים ל-Firestore ממשיכים לרוץ. ב-Flutter זה `IndexedStack`.

### קשרים ישירים בין יכולות

הטבלה המלאה של מי מייבא את מי נוצרה אוטומטית: [נספח א](#נספח-א-גרף-הייבוא-המלא). אלה הקשרים החוצים יכולות, שהכי קל לפספס:

| מ- | אל | מה עובר | למה |
|---|---|---|---|
| `ChecklistView` | `Shell` → `ReportView` | `onReport(type)` הופך ל-`reportPreset={type, n}` ומחליף לשונית | "לדיווח עם תמונות" פותח את הטופס על הסוג הנכון |
| `ChecklistView` | `reports/data` | `sendReport(profile, {...emptyDraft(), type:'patrol'}, item)` | "ביצעתי סיור" יוצר דיווח סיור וסימון יחד |
| `ChecklistView` | `reports/outbox` | `useOutbox()` | משימה שהדיווח שלה בתור מוצגת כ"ממתין לשליחה" |
| `ReportView` | `checklist/data` | `useTemplate`, `useChecks`, `itemForReport`, `pendingItemIds` | לחשב איזו משימה הדיווח מסמן |
| `reports/data` | `checklist/data` | `addCheck(batch, ...)` | הדיווח והסימון נכתבים באותו batch |
| `reports/outbox` | `checklist/data` | `addCheck(batch, ...)` | כך גם בשליחה מהתור, עם השעה המקורית |
| `reports/data` | `reports/outbox` | `enqueue`, `flushOutbox`, `isQueued` | דיווח עם תמונות עובר תמיד דרך התור |
| `reports/outbox` | `reports/data` | `photoDoc`, `photoPath`, `reportDoc` | בניית המסמכים (תלות דו-כיוונית) |
| `reports/data`, `ReportView`, `ChecklistView` | `checklist/shift` | `shiftKey()` | כל דיווח וסימון שייך ללילה |
| `LogView` | `checklist/shift` | `shiftKey`, `weekStart`, `weekNights`, `addNights`, `nightLabel`, `shiftDates` | הלוח השבועי |
| `LogView` | `reports/data`, `reports/outbox` | `useShiftReports`, `usePhotoUrls`, `useOutbox` | דיווחים שנשלחו ודיווחים שממתינים |
| `Shell` | `reports/outbox` | `flushOutbox`, `useOutbox` | שליחת התור ברקע, ואזהרה ביציאה |
| `auth/session` | `reports/outbox` | `clearOutbox` | יציאה מוחקת את התור |
| `admin/data` | `auth/session` | `toProfile` | אותה המרה של מסמך למשתמש |
| `Login` | `app/pwa` | `useNeedRefresh`, `applyUpdate` | במסך הכניסה גרסה חדשה נטענת מיד |
| `MapView`, `RecordsView`, `PlaceOnMap` | `map/data` | `useMapData`, `useMapImage`, `markerOf`, `savePoint`, `deletePoint` | אותה שכבת נתונים |
| כל מי שכותב | `Toast` | `toast(text)` | הודעה גלובלית |

### קשרים עקיפים, שלא רואים בייבוא

| הקשר | מי כותב | מי מקבל | מנגנון |
|---|---|---|---|
| הודעה קופצת | כל קומפוננטה דרך `toast()` | `Toaster` ב-`App` | אירוע `window` בשם `pkh-toast` |
| הודעת ניתוק | `signOutAndClear(notice)` | `Login` דרך `takeNotice()` | `sessionStorage['pkh_notice']`, ואז טעינת דף מחדש |
| מצב בהיר/כהה | `useTheme` | סקריפט ב-`index.html` לפני הציור | `localStorage['pkh_theme']` |
| גרסה חדשה | Service Worker | `PwaControls`, `Login` | מאזינים ב-`pwa.ts` |
| נקודה שהקב"ט שמר | `savePoint` | `MapView` אצל כולם, `RecordsView`, `PlaceOnMap` | מאזין בזמן אמת על `points` |
| דיווח ששומר שלח | `sendReport`, `flushOutbox` | `LogView` אצל כולם | מאזין על `reports` |
| סימון משימה | `addCheck` | `ChecklistView`, `ReportView` אצל כולם | מאזין על `checks` |
| רשימת המשימות | `saveTemplate` | `ChecklistView`, `ReportView` אצל כולם | מאזין על `checklist/main` |
| השבתת משתמש | `setUserActive` | `useSession` אצל אותו משתמש | מאזין על `users/{uid}`, ואז ניתוק מיידי |
| שינוי שם, תפקיד | `updateUser` | `useSession` אצל אותו משתמש | אותו מאזין: הכותרת והלשוניות מתעדכנות מיד |

---

## 3. משאבים חיצוניים

### Firebase Authentication

| נושא | ערך |
|---|---|
| ספק | Email/Password. **חייב להישאר פעיל עם הרשמה עצמית** (Enable create), כי הקב"ט יוצר חשבונות מהאפליקציה |
| גזירת אימייל | `` `${id}@guards.invalid` `` (`idToEmail`) |
| גזירת סיסמה | `` `pkh-${id}` `` (`idToPassword`) |
| שימוש | `signInWithEmailAndPassword` ב-`Login`; `onAuthStateChanged`, `signOut` ב-`session`; `createUserWithEmailAndPassword`, `signInWithEmailAndPassword` על **מופע Firebase נפרד** ב-`api.ts` |
| הגישה בפועל | נקבעת רק לפי `users/{uid}` עם `active == true`, דרך ה-Rules. חשבון Auth לבדו לא רואה כלום |

> ⚠️ **תאימות:** הגזירה חייבת להיות זהה בדיוק ב-Flutter, אחרת משתמשים קיימים לא יוכלו להיכנס. כך גם הנרמול של הת.ז ל-9 ספרות.

**הסיכון שנלקח בהחלטת המשתמש:** מי שיודע ת.ז של שומר פעיל יכול להיכנס בשמו. המערכת החדשה יורשת את הסיכון הזה אם לא יוחלט אחרת.

### Firebase Firestore

| נושא | ערך |
|---|---|
| אזור | `me-west1` (תל אביב) |
| מטמון | `persistentLocalCache` עם `persistentMultipleTabManager`. נמחק ביציאה |
| אינדקסים | אין אינדקסים מותאמים (`firestore.indexes.json` ריק) |
| מכסות חינמיות | 1GB, 50K קריאות ו-20K כתיבות ביום. בחריגה השירות נעצר, בלי חיוב |
| מגבלת מסמך | 1MB. לכן תמונות נדחסות, ומסמך תמונה מוגבל ב-Rules ל-פחות מ-1,000,000 בתים |

**כל הגישות ל-Firestore בקוד:**

| פעולה | אוסף | קובץ / פונקציה | סוג |
|---|---|---|---|
| האזנה | `users/{uid}` | `session.useSession` | `onSnapshot` עם `includeMetadataChanges` |
| האזנה | `users` לפי `name` | `admin/data.useUsers` | `onSnapshot` |
| האזנה | `audit` לפי `at desc`, עד 20 | `admin/data.useAudit` | `onSnapshot` |
| קריאה | `userPrivate/{uid}` | `UserCard` | `getDoc` |
| קריאה | `users/{uid}` | `api.createUser` | `getDoc`, לבדיקת כפילות |
| batch | `users`, `userPrivate`, `audit` | `api.createUser`, `updateUser`, `setUserActive` | `writeBatch` |
| האזנה | `maps/site` | `map/data.useMapData` | `onSnapshot` עם `includeMetadataChanges` |
| האזנה | `areas`, `layers`, `points` | `map/data.useMapData` | `onSnapshot` |
| קריאה | `mapImages/{id}` | `map/data.useMapImage` | `getDocFromCache`, ואז `getDocFromServer` |
| כתיבה | `points/{id}` | `map/data.savePoint` | `setDoc`, החלפה מלאה |
| מחיקה | `points/{id}` | `map/data.deletePoint` | `deleteDoc` |
| האזנה | `reports` בטווח `shift` | `reports/data.useShiftReports` | `onSnapshot` עם `includeMetadataChanges` |
| קריאה | `reportPhotos/{id}` | `reports/data.loadPhoto` | `getDoc` |
| batch | `reports` + `checks` | `reports/data.sendReport`, `outbox.sendEntry` | `writeBatch` |
| כתיבה | `reportPhotos/{id}` | `outbox.sendEntry` | `setDoc` |
| קריאה | `reports/{id}` | `outbox.sendEntry` | `getDocFromServer`, נגד כתיבה כפולה |
| האזנה | `checklist/main` | `checklist/data.useTemplate` | `onSnapshot` |
| כתיבה | `checklist/main` | `checklist/data.saveTemplate` | `setDoc` |
| האזנה | `checks` לפי `shift` | `checklist/data.useChecks` | `onSnapshot` |
| batch | `checks` | `checklist/data.markDone` | `writeBatch` |
| ניקוי | כל המטמון | `session.signOutAndClear` | `terminate`, `clearIndexedDbPersistence` |

### Firebase Hosting

מארח רק את גרסת ה-Web (`dist`, עם rewrite של הכול ל-`/index.html`). אפליקציית Flutter לטלפון לא צריכה אותו.

### Google Fonts

`Rubik` במשקלים 400, 500 ו-700, נטען מ-`fonts.googleapis.com` ונשמר במטמון על ידי ה-Service Worker. 💡 ב-Flutter עדיף לארוז את הפונט בתוך האפליקציה, כדי שיעבוד בלי קליטה.

### יכולות דפדפן ומכשיר

| יכולת | איפה | למה | 💡 ב-Flutter |
|---|---|---|---|
| IndexedDB (`pkh-outbox`/`reports`) | `outbox.ts` | תור דיווחים עם תמונות | Drift / Hive / sqflite + קבצים |
| `localStorage['pkh_theme']` | `theme.ts`, `index.html` | בחירת מצב תצוגה | `shared_preferences` |
| `sessionStorage['pkh_notice']` | `session.ts` | הודעה אחרי טעינה מחדש | משתנה בזיכרון; אין טעינה מחדש |
| `navigator.onLine`, אירועי `online`/`offline` | `online.ts`, `api.ts`, `data.ts`, `outbox.ts`, `Shell` | בדיקת קליטה | `connectivity_plus` |
| `visibilitychange` | `Shell` | שליחת התור בחזרה לאפליקציה | `AppLifecycleListener` |
| קלט קובץ (`input type=file`, `accept=image/*`, `multiple`) | `ReportView` | צילום או בחירה של תמונות | `image_picker` |
| Canvas + `toBlob` | `photos.ts` | דחיסת תמונות | `image` / `flutter_image_compress` |
| Object URL | `photos.ts`, `usePhotoUrls`, `useMapImage` | הצגת Blob | `Image.memory` |
| קישור `tel:` | `UserCard` | התקשרות לשומר | `url_launcher` |
| `matchMedia('prefers-color-scheme')` | `theme.ts` | מצב לפי הטלפון | `ThemeMode.system` |
| Service Worker, Manifest | `pwa.ts`, `vite.config.ts` | התקנה, עדכון, אופליין | לא רלוונטי בטלפון; רלוונטי רק ל-Flutter Web |
| `beforeinstallprompt`, `appinstalled`, `display-mode` | `pwa.ts` | כפתור "התקנה" | לא רלוונטי בטלפון |
| `window.confirm` | `Shell` | אזהרה ביציאה עם תור לא ריק | `showDialog` |
| `Escape` במקלדת | `Sheet`, `PhotoViewer` | סגירה | כפתור חזרה של המערכת |

### סקריפטי Node (לא חלק מהאפליקציה)

**לא צריך לשכתב אותם.** הם כותבים לאותו Firestore דרך Admin SDK, ויכולים לשמש גם את גרסת ה-Flutter.

| סקריפט | פקודה | מה עושה |
|---|---|---|
| `scripts/emulators.mjs` | `npm run emulators` | מפעיל אמולטורים (Auth `9099`, Firestore `8080`, UI `4000`). מוצא Java 21, ומתקן נתיב זמני ב-Windows |
| `scripts/seed-dev.mjs` | `npm run seed-dev` | קב"ט, שני שומרים, ומפה עם נקודות דוגמה. בטוח להרצה חוזרת |
| `scripts/seed-map.mjs` | `npm run seed-map -- --emulator [--demo]` או `--project <id>` | תמונה, `maps/site`, `areas`, `layers`, שערים (רק אם לא קיימים), נקודות דוגמה. מוחק שכבות שאינן ברשימה ונקודות `demo` |
| `scripts/create-officer.mjs` | `npm run create-officer -- --name .. --id .. --phone ..` | הקב"ט הראשון, כולל רשומת `audit` בשם "התקנה" |

**נתוני בדיקה (לא אמיתיים):** קב"ט `123456782`, שומרים `000000018` ו-`000000026`.

---

## 4. מודל הנתונים והרשאות

ה-Rules המלאים נמצאים ב[נספח ד](#נספח-ד-firestorerules-כלשונו). **הם לא משתנים בהסבה**, כי Flutter מדבר עם אותו Firestore. זו שכבת ההגנה שנשארת במקומה.

### פונקציות הרשאה

| פונקציה | משמעות |
|---|---|
| `canUseApp()` | מחובר, קיים `users/{uid}`, ו-`active == true` |
| `isOfficer()` | `canUseApp()` וגם `role == 'officer'` |

### אוספים

#### `users/{uid}`
| שדה | סוג | הערה |
|---|---|---|
| `name` | string | 2–60 תווים |
| `role` | `guard` / `officer` | |
| `active` | bool | |
| `createdAt` | timestamp | שעת שרת |
| `createdBy` | string | uid של הקב"ט, או `setup-script` / `seed-dev` |

**קריאה:** המשתמש עצמו (גם כשהוא לא פעיל, כדי לדעת להתנתק) או קב"ט. **יצירה:** קב"ט, רק יחד עם `userPrivate` באותו batch. **עדכון:** קב"ט, רק `name`, `role`, `active`, ולא את התפקיד וההשבתה של עצמו. **מחיקה:** אסורה.

#### `userPrivate/{uid}`
| שדה | סוג | הערה |
|---|---|---|
| `idNumber` | string | בדיוק 9 ספרות. לא משתנה |
| `phone` | string | `^05[0-9]{8}$`. יכול לחסור |

**קריאה וכתיבה:** קב"ט בלבד. בעדכון רק `phone`. אסור להציג ת.ז וטלפון לאף אחד מלבד הקב"ט.

#### `audit/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `action` | `user.create` / `user.update` / `user.deactivate` / `user.activate` | |
| `actorUid`, `actorName` | string | חייבים להתאים לכותב ולשם שלו |
| `targetUid`, `targetName` | string | |
| `at` | timestamp | שעת שרת |

**קריאה ויצירה:** קב"ט. **אין** עריכה ומחיקה.

#### `maps/site`
| שדה | סוג | הערה |
|---|---|---|
| `name` | string | |
| `image` | string | נתיב מסמך, `mapImages/site` |
| `width`, `height` | number | גודל התמונה בפיקסלים |
| `focus` | `{x1,y1,x2,y2}` | אזור האתר בתמונה, אליו מתמקדים ב"כל האתר" |

#### `mapImages/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `data` | Bytes | קובץ JPEG, עד 1MB |

`maps` ו-`mapImages`, וגם `areas` ו-`layers`: **קריאה** ב-`canUseApp()`, **כתיבה** רק מהסקריפטים (Admin SDK עוקף Rules).

#### `areas/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `name` | string | |
| `order` | number | סדר הצגה |
| `poly` | `{x,y}[]` או null | פוליגון על מפת האתר; `null` בשטח החיצוני |

המזהים והסדר: `out` (שטח חיצוני), `b1` (מבנה 1), `b2`, `b3`, `b4`, `oshra` (אושרה), `east` (מסדרון מזרחי), `chill` (צילרים).

#### `layers/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `name` | string | |
| `color` | string | `#RRGGBB` |
| `icon` | string | מפתח ברשימת האייקונים |
| `order` | number | |
| `subs` | array (רשות) | תתי-שכבה: `{id, name, group?, color?, icon?, fill?}` |

**הערכים הנוכחיים:**

| שכבה (`id`) | שם | צבע | אייקון | תתי-שכבה |
|---|---|---|---|---|
| `equip` | ציוד כיבוי אש | `#D93A3F` | `ext` | ראו למטה |
| `alarm` | אזעקה | `#7A5AE0` | `bell` | ראו למטה |
| `cam` | מצלמות ושופרים | `#55687A` | `cam` | אין |
| `smoke` | גלאי עשן | `#B07800` | `flame` | אין |
| `gate` | שערים ודלתות | `#2B74D0` | `gate` | אין |

| תת-שכבה (`id`) | שכבה | שם | `group` | צבע | אייקון | `fill` | סימון |
|---|---|---|---|---|---|---|---|
| `cabinet` | `equip` | ארון ציוד כיבוי אש | ארונות אדומים | `#D93A3F` | — | `#D93A3F` | עיגול אדום, אדום בפנים |
| `hose` | `equip` | גלגלון כיבוי אש | ארונות אדומים | `#D93A3F` | — | `#111111` | עיגול אדום, שחור בפנים |
| `cart` | `equip` | עגלות צהובות | — | `#E0A800` | `cart` | — | עיגול צהוב עם אייקון |
| `cannon` | `equip` | תותחים | — | `#C2410C` | `cannon` | — | עיגול כתום עם אייקון |
| `magnet` | `alarm` | מגנט (דלת) | — | של השכבה | `magnet` | — | עיגול סגול עם אייקון |
| `volume` | `alarm` | גלאי נפח | — | של השכבה | `bell` | — | עיגול סגול עם אייקון |
| `laser` | `alarm` | קרן לייזר | — | של השכבה | `laser` | — | עיגול סגול עם אייקון |

#### `points/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `areaId` | string | חייב להתקיים ב-`areas` |
| `layerId` | string | חייב להתקיים ב-`layers` |
| `subId` | string, רשות | ה-Rules **לא** בודקים שהוא שייך לשכבה |
| `x`, `y` | number | פיקסלים על התמונה, מהפינה השמאלית העליונה. 0–10000 |
| `name` | string | לא ריק, עד 100 |
| `desc` | string | עד 1000 |
| `details` | `{k,v}[]` | עד 30 |
| `status` | `demo` / `partial`, רשות | רק מהסקריפטים. שמירה מהאפליקציה מוחקת אותו |
| `updatedBy`, `updatedAt` | string, timestamp | כששמר קב"ט; חייבים להתאים לכותב ולשעת השרת |

**קריאה:** `canUseApp()`. **יצירה, עדכון, מחיקה:** קב"ט. השמירה היא `set` מלא, בלי merge.

#### `reports/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `type` | `close` / `open` / `patrol` / `incident` / `problem` | |
| `guardUid`, `guardName` | string | חייבים להתאים לכותב ולשם הנוכחי שלו |
| `note` | string | עד 2000 |
| `alarm` | bool או null | ראו טבלת הכללים |
| `alarmMode` | `full` / `house2` / `house1` או null | חסר בדיווחים ישנים |
| `photos` | `{path,w,h}[]` | עד 20. `path` הוא נתיב המסמך |
| `shift` | string | `YYYY-MM-DD`, תאריך תחילת הלילה |
| `clientTime` | timestamp | מתי נשלח מהטלפון; לפיו ממיינים ומציגים. עד 5 דקות קדימה משעת השרת |
| `createdAt` | timestamp | שעת שרת |

**כללי התוכן** (נאכפים פעמיים: `validateDraft` באפליקציה ו-`validReport` ב-Rules):

| סוג | תמונות | `note` | `alarm` | `alarmMode` |
|---|---|---|---|---|
| `close` | לפחות 1 | רשות | bool | אם `alarm` אז חובה, אחרת null |
| `open` | לפחות 1 | רשות | bool | null |
| `patrol` | **בדיוק 0** | רשות | null | null |
| `incident` | רשות | חובה (לא ריק) | null | null |
| `problem` | רשות | חובה (לא ריק) | null | null |

**קריאה:** כל משתמש פעיל. **יצירה:** כל משתמש פעיל, בשמו. **אין** עריכה ומחיקה, גם לא לקב"ט.

#### `reportPhotos/{reportId}-{n}`
| שדה | סוג | הערה |
|---|---|---|
| `reportId` | string | `^[A-Za-z0-9]{20}$`, כלומר מזהה אוטומטי של Firestore |
| `guardUid` | string | הכותב |
| `data` | Bytes | פחות מ-1,000,000 בתים |

`n` מתחיל ב-1. **כתיבה:** מותרת רק כל עוד הדיווח עצמו **לא קיים**. אחרי זה התמונה נעולה, ולכן סדר הכתיבה הוא תמונות ואז דיווח. **אין** מחיקה.

#### `checklist/main`
| שדה | סוג | הערה |
|---|---|---|
| `items` | `{id,title,time,link}[]` | עד 50. `link`: `close` / `open` / `patrol` / null |
| `updatedBy`, `updatedAt` | string, timestamp | |

**קריאה:** כל משתמש פעיל. **כתיבה:** קב"ט. עד שהקב"ט שומר, משתמשים בברירת המחדל: סגירת שערים `21:30` (`close`), סיור `22:00` (`patrol`), פתיחת שערים `05:00` (`open`).

#### `checks/{id}`
| שדה | סוג | הערה |
|---|---|---|
| `shift` | string | `YYYY-MM-DD` |
| `itemId` | string | עד 60 |
| `title` | string | עד 200. נשמר עותק, כדי להציג גם משימה שהוסרה |
| `guardUid`, `guardName` | string | חייבים להתאים לכותב |
| `clientTime` | timestamp | עד 5 דקות קדימה |
| `at` | timestamp | שעת שרת |
| `reportId` | string, רשות | כשסומן דרך דיווח; הדיווח חייב להיכתב באותו batch ובאותו שומר |

**קריאה:** כל משתמש פעיל. **יצירה:** כל משתמש פעיל. **אין** עריכה ומחיקה. כמה סימונים לאותה משימה מותרים; מוצג הראשון לפי זמן.

### מזהה משמרת

לילה אחד, 21:00–05:00. המשמרת מזוהה לפי תאריך תחילתה. **כל מה שקורה לפני 12:00 בצהריים שייך ללילה של אתמול.** החישוב לפי שעון המכשיר המקומי.

---

## 5. הקומפוננטות, אחת אחת

לכל קומפוננטה: מה היא מכילה, מה היא עושה, ואיך היא מתחברת. "ייבוא" מלא נמצא ב[נספח א](#נספח-א-גרף-הייבוא-המלא).

### 5.1 הפעלה ומעטפת

#### `index.html`
- **מכיל:** `lang="he" dir="rtl"`, viewport עם `viewport-fit=cover`, צבע שורת מערכת `#16222D`, כותרת "בית האריזה – מערכת שומרים", קישורים לאייקונים ולפונט Rubik.
- **פעולה:** סקריפט קטן לפני הציור הראשון קורא `pkh_theme`, ומחיל את `data-theme` ואת צבע השורה (`#FFFFFF` בבהיר). כך אין הבהוב.
- **חיצוני:** Google Fonts, `localStorage`.

#### `src/main.tsx`
- **פעולה:** מרנדר את `App` בתוך `StrictMode`, מייבא את `pwa.ts` (רישום Service Worker מיד) ואת `global.css`.

#### `src/app/App.tsx`
- **מצב:** `useSession()`.
- **תצוגה:** `loading` מציג splash (`.brand-mark` של 56×56 במרכז). `signedOut` מציג `Login`. `ready` מציג `Shell`. `Toaster` תמיד.
- **קשרים:** `session`, `Login`, `Shell`, `Toast`.

#### `src/app/Shell.tsx`
- **מקבל:** `profile`.
- **מצב:** `tab` (ברירת מחדל `map`), `reportPreset`, `online`, `waiting` (דיווחים של המשתמש בתור).
- **מכיל:** כותרת (לוגו, "בית האריזה", `{שם}, {תפקיד}` ו-` · אין קליטה` אם אין חיבור, `PwaControls`, `ThemeToggle`, "יציאה"); `main` עם כל המסכים; שורת לשוניות תחתונה.
- **לשוניות לפי הסדר:** `map` מפה, `report` דיווח, `log` יומן משמרת, `checklist` צ'ק ליסט, `records` שכבות (קב"ט), `users` שומרים (קב"ט). ה-SVG שלהן ב[נספח ג](#נספח-ג-אייקונים-כלשונם).
- **פעולות:**
  - **שליחת התור:** `flushOutbox(profile)` בעלייה, בחזרת קליטה, כשהאפליקציה חוזרת לחזית, וכל 60 שניות.
  - **יציאה:** אם יש תור, `confirm`: "יש דיווח אחד / N דיווחים עם תמונות שעוד לא נשלחו. יציאה תמחק אותם מהטלפון. לצאת בכל זאת?". אחר כך `signOutAndClear()`.
  - **`openReport(type)`:** קובע `reportPreset={type, n: Date.now()}` ועובר ללשונית דיווח.
- **קשרים:** כל המסכים, `ErrorBoundary`, `outbox`, `session`, `online`. מעביר `active={tab==='map'}` ל-`MapView`, ו-`onReport` ל-`ChecklistView`.

#### `src/app/pwa.ts`
- **פעולה:** רישום Service Worker בטעינה. בדיקת גרסה חדשה כל שעה. תופס מוקדם את `beforeinstallprompt`.
- **חושף:** `useNeedRefresh()`, `applyUpdate()`, `useInstallState()` (`prompt`/`installed`/`null`), `promptInstall()`.
- **חיצוני:** Service Worker, אירועי התקנה.
- 💡 **Flutter:** לא נדרש בטלפון. נדרש רק אם בונים Flutter Web.

#### `src/app/PwaControls.tsx`
- **תצוגה:** אם יש גרסה חדשה, כפתור `ghost` "עדכון". אחרת, אם אפשר להתקין (או באייפון), כפתור "התקנה". באייפון פותח `Sheet` עם הוראות: "התקנה במסך הבית", "באייפון ההתקנה נעשית מ-Safari:", ו-3 שלבים: "לוחצים על כפתור השיתוף (ריבוע עם חץ למעלה).", "בוחרים \"הוסף למסך הבית\".", "לוחצים \"הוסף\". האייקון יופיע במסך הבית.", ו"הבנתי". אם מותקן או שהדפדפן לא מציע, לא מוצג כלום.

#### `src/app/ThemeToggle.tsx`
- **תצוגה:** `.ghost.icon-btn`: שמש במצב כהה (מעבר לבהיר), ירח במצב בהיר.
- **קשרים:** `useTheme`.

#### `vite.config.ts` ו-`firebase.json`
- **Manifest:** שם "בית האריזה – מערכת שומרים", קצר "שומרים", `standalone`, רקע `#0E171F`, צבע `#16222D`, אייקונים 192, 512, ו-512 maskable.
- **Service Worker:** `registerType: prompt`. שומר רק קבצי אפליקציה ופונטים, **לא** נתונים. מסך הכניסה טוען גרסה חדשה מיד.
- **`firebase.json`:** Rules, אינדקסים, אזור `me-west1`, Hosting, ופורטים של האמולטורים.

### 5.2 קומפוננטות משותפות

#### `Sheet` (`src/components/Sheet.tsx`)
- **מקבל:** `open`, `onClose`, `children`.
- **תצוגה:** רקע כהה לכל המסך, וחלונית שעולה מלמטה עם ידית. התוכן נשאר ב-DOM גם כשסגור (`inert`).
- **פעולות:** לחיצה על הרקע או `Escape` סוגרים.
- **משמש את:** `PwaControls`, `MapView`, `LogView`, `ChecklistView`, `RecordsView`, `UsersView`.
- 💡 **Flutter:** `showModalBottomSheet` עם `isScrollControlled: true`, `maxHeight` של 82%.

#### `Toast` (`src/components/Toast.tsx`)
- **חושף:** `toast(text)` ו-`<Toaster/>`.
- **פעולה:** אירוע `pkh-toast` על `window`. הודעה מוצגת 2,200ms; הודעה חדשה מחליפה ומאפסת את הטיימר.
- 💡 **Flutter:** `SnackBar` בצורה מותאמת, או `Overlay`, עם `GlobalKey<ScaffoldMessengerState>`.

#### `ErrorBoundary` (`src/components/ErrorBoundary.tsx`)
- **פעולה:** תקלה במסך אחד לא מפילה את האפליקציה. מציג "משהו השתבש במסך הזה." וכפתור "טעינה מחדש של המסך".
- 💡 **Flutter:** `ErrorWidget.builder` ו-`FlutterError.onError`.

#### `PhotoViewer` (`src/components/PhotoViewer.tsx`)
- **מקבל:** `src`, `onClose`.
- **תצוגה:** תמונה על כל המסך, על רקע שחור 92%. לחיצה או `Escape` סוגרים. בלי זום.

#### `icons` (`src/components/icons.tsx`)
- **חושף:** `ICONS` (מילון SVG), `pinHTML(color, icon, extra, fill)` ל-Leaflet, `<Pin color icon fill/>`.
- **כלל הסימון:** אם יש `fill`, עיגול `ring` בלי אייקון. אחרת עיגול בצבע עם אייקון לבן.

### 5.3 ספריות (`src/lib`)

#### `firebase.ts`
- **חושף:** `firebaseConfig`, `useEmulators`, `AUTH_EMULATOR`, `app`, `auth`, `db`.
- **הגדרות:** מ-`VITE_FIREBASE_*` (מפתח, דומיין, פרויקט, app id). `VITE_USE_EMULATORS=true` מחבר ל-Auth `127.0.0.1:9099` ול-Firestore `127.0.0.1:8080`.
- 💡 **Flutter:** `flutterfire configure` מייצר `firebase_options.dart`. באמולטור אנדרואיד הכתובת היא `10.0.2.2` ולא `127.0.0.1`.

#### `api.ts` (הפעולות של הקב"ט על משתמשים)
| פונקציה | פעולה |
|---|---|
| `AppError` | שגיאה עם הודעה בעברית שמוצגת כמו שהיא |
| `requireOnline()` | בלי קליטה זורק "אין חיבור לרשת. נסו שוב כשיש קליטה." |
| `authAccountFor(id)` | מופע Firebase נפרד (`create-user-{time}`) עם persistence בזיכרון, כדי שהקב"ט יישאר מחובר. מנסה ליצור; אם האימייל תפוס מנסה להיכנס; אם גם זה נכשל: "כבר קיים חשבון כניסה לתעודת הזהות הזו, ואי אפשר להשתמש בו. פנו למי שמתחזק את המערכת." מוחק את המופע בסוף |
| `createUser(actor, {name,idNumber,phone,role})` | `authAccountFor`; אם `users/{uid}` קיים: "כבר רשום משתמש עם תעודת הזהות הזו."; batch של `users` + `userPrivate` + `audit` |
| `updateUser(actor, target, {name,role,phone?})` | "אי אפשר לשנות את התפקיד של עצמך." batch: `users`; אם `phone` נשלח, `userPrivate` עם merge (ריק = מחיקת השדה); `audit`. **`phone` שלא נשלח = בלי שינוי** |
| `setUserActive(actor, target, active)` | "אי אפשר להשבית את עצמך." batch: `users.active` + `audit` |
| `errorMessage(e)` | `AppError` כמו שהיא; `*unavailable` או `auth/network-request-failed`: "אין חיבור לרשת. נסו שוב כשיש קליטה."; `permission-denied`: "אין הרשאה לפעולה הזו."; אחרת: "משהו השתבש. נסו שוב." |

#### `ids.ts`
| פונקציה | לוגיקה |
|---|---|
| `normalizeIsraeliId(raw)` | משאיר ספרות; אורך 5–9; משלים אפסים ל-9; ספרת ביקורת (כפל 1,2 לסירוגין, מעל 9 פחות 9, סכום מתחלק ב-10). מחזיר null אם לא תקין |
| `idToEmail(id)` | `` `${id}@guards.invalid` `` |
| `idToPassword(id)` | `` `pkh-${id}` `` |
| `normalizeIsraeliMobile(raw)` | משאיר ספרות ו-`+`; ממיר `+972` / `972` ל-`0`; חייב להתאים ל-`^05\d{8}$` |

#### `format.ts`
`fmtDate` (`he-IL`), `fmtTime` (`he-IL`, שעה ודקה בשתי ספרות), `initials(name)` (אות ראשונה משתי המילים הראשונות).

#### `online.ts`
`useOnline()`: האם יש רשת לפי הדפדפן.

#### `theme.ts`
`useTheme()` מחזיר `[theme, toggle]`. `effective()` מחשב את המצב הנוכחי, ו-`apply(t)` מחיל אותו. בלי בחירה עוקב אחרי הטלפון. בחירה נשמרת ב-`pkh_theme`, ומעדכנת `data-theme` ואת צבע השורה: בהיר `#FFFFFF`, כהה `#16222D`.

#### `types.ts`
`Role`, `ROLE_NAMES`, `Profile {uid,name,role,active}`, `AuditAction`, `AuditEntry`.

### 5.4 כניסה (`src/features/auth`)

#### `session.ts`
- **`useSession()`:** מחזיר `{status:'loading'}`, `{status:'signedOut'}` או `{status:'ready', profile}`.
  - מאזין ל-`onAuthStateChanged`. אם יש משתמש, מאזין ל-`users/{uid}` עם `includeMetadataChanges`.
  - אם המסמך חסר ומגיע מהמטמון: **מחכים לשרת** (בלי קליטה המטמון עוד ריק).
  - אם חסר מהשרת או `active != true`: `signOutAndClear('המשתמש לא פעיל. לפרטים פנו לקב"ט.')`.
  - שגיאת האזנה: `signOutAndClear('אין הרשאה. התחברו מחדש.')`.
- **`signOutAndClear(notice?)`:** שומר הודעה, `signOut`, `terminate`, מחיקת מטמון Firestore, `clearOutbox`, טעינת הדף מחדש.
- **`takeNotice()`:** קורא ומוחק את ההודעה.
- **`toProfile(uid, d)`:** `active` הוא `true` רק אם הערך הוא בדיוק `true`.

#### `Login.tsx`
- **מצב:** `idNumber`, `err` (מתחיל מההודעה של `takeNotice`), `busy`.
- **תצוגה:** לוגו 56×56, "מערכת שומרים / בית האריזה", "כניסה עם תעודת זהות. רק מי שהקב"ט רשם יכול להיכנס.", שדה "תעודת זהות" (ספרות, `maxLength 9`), שגיאה, "כניסה" / "מתחבר…".
- **פעולה:** `normalizeIsraeliId`; אם לא תקין: "מספר תעודת הזהות לא תקין."; `signInWithEmailAndPassword`.
- **שגיאות (`loginError`):** `auth/invalid-credential`, `wrong-password`, `user-not-found`, `invalid-email`: "תעודת הזהות לא רשומה במערכת. לרישום פנו לקב"ט."; `auth/user-disabled`: "המשתמש לא פעיל. לפרטים פנו לקב"ט."; `auth/too-many-requests`: "יותר מדי ניסיונות. נסו שוב בעוד כמה דקות."; אחרת `errorMessage`.
- **גרסה חדשה:** נטענת מיד, כי אין עבודה שתלך לאיבוד.

### 5.5 מפה (`src/features/map`)

#### `types.ts`
`XY`, `SiteMap`, `Area`, `SubLayer`, `Layer`, `MapPoint`, `MapData`.

#### `data.ts`
| פונקציה | פעולה |
|---|---|
| `markerOf(layer, {subId})` | `{color, icon, fill, subName}`: לפי תת-השכבה, ואם אין, לפי השכבה |
| `PointDraft` | `{subId, areaId, name, desc, details}` |
| `commitWrite(write)` | בלי קליטה לא מחכה (Firestore שומר ושולח אחר כך) ומחזיר `queued`. אחרת ממתין ומחזיר `sent` |
| `savePoint(me, id, layerId, draft, x, y)` | `set` מלא. עם `trim`; פרטים ריקים (`k` או `v`) מסוננים. `subId` רק אם יש. **בלי `status`** |
| `deletePoint(id)` | מחיקה |
| `useMapData()` | `null` בטעינה, `missing` אם אין `maps/site` (אישור מהשרת), `error`, או `{site, areas, layers, points}`. `areas` ו-`layers` ממוינים לפי `order` |
| `useMapImage(path)` | קודם מהמטמון, ואז מהשרת. `null` בטעינה, `error` אם אין בכלל. בלי קליטה עובד מהמטמון |

#### `SubChips.tsx`
| מה | פעולה |
|---|---|
| `subGroups(layer, points)` | פנימית: מקבצת לפי `group ?? name`, וכוללת רק תתי-שכבה שיש להן נקודות |
| `SubChips` | שורת צ'יפים של תתי-שכבה. מקבל `layer`, `points`, `hidden`, `onToggle`, `className`, `title`. מוצג רק כשיש **2 בחירות ומעלה**. על הצ'יפ: נקודת צבע לכל תת-שכבה בקבוצה, השם, ומספר. דולק = לא מוסתר |
| `toggleHidden(hidden, subs)` | אם אף אחת מהקבוצה לא מוסתרת, מסתיר את כולן; אחרת מציג את כולן |
| `showWhole(hidden, layer)` | מוריד הסתרה של תתי-השכבה של השכבה |

**משמש את:** `SiteMapView`, `Records`.

#### `MapView.tsx`
**`MapView({active})`:** טוען `useMapData` ו-`useMapImage`. בזמן טעינה מציג כותרת "מפה" עם הודעה:
- `missing`: "המפה עוד לא נטענה למערכת."
- `error`: "לא הצלחנו לטעון את המפה. בדקו את החיבור ונסו שוב."
- טעינה: "טוען מפה…"

**`SiteMapView`:**

- **מצב:** `areaId` (`null` = כל האתר), `selLayers`, `hiddenSubs`, `point`, `mode` (`point` / `list` / `areas`), `sheetOpen`, `mapVersion`.
- **סרגל עליון (`.map-panel`):**
  - **כל האתר:** כותרת "כל האתר", צ'יפים של מערכים (עם מספר נקודות, אם יש), והודעה "לחצו על מבנה במפה או בחרו מערך".
  - **מערך:** כפתור "כל האתר" עם חץ; שם המערך עם חץ למטה (פותח רשימת מערכים); "רשימה · N" אם יש נקודות מוצגות; צ'יפ "הכול" וצ'יפים של השכבות שיש להן נקודות במערך; שורות `SubChips`; הודעה: "עדיין לא הוגדרו נקודות במערך הזה" או "בחרו שכבה כדי להציג אותה על המפה".
- **מפה (Leaflet):**
  - **יצירה:** `CRS.Simple`, `zoomSnap: 0.25`, בלי attribution, כפתורי זום בפינה שמאלית למטה, וכפתור "התאמה למסך" מעליהם. `maxBounds` הם גבולות התמונה עם 200 פיקסלים נוספים, `maxBoundsViscosity: 0.8`.
  - **המרת קואורדינטות:** `[H - y, x]`.
  - **התאמה (`fitTo`):** `fitBounds`, ואז `minZoom` = הקטן מבין (התאמת כל התמונה, הזום הנוכחי) פחות 0.5. מערך: `padding` של 24. כל האתר: אל `focus`, `padding` של 6.
- **ציור:**
  - **כל האתר:** פוליגון לכל מערך, לחיץ, `#F2B705`, עובי 2, מילוי 12%.
  - **מערך עם פוליגון:** מסכה `#081018` בשקיפות 62% מסביב (פוליגון עם חור), ומסגרת `#F2B705` בעובי 3.
  - **שטח חיצוני:** מבנים בקו לבן מקווקו (`4 4`), עובי 1, שקיפות 50%, בלי מילוי, ולחיצים למעבר למערך.
  - **נקודות:** סיכה 30×30 שמרכזה בנקודה. נבחרת מקבלת מסגרת `sel`.
- **סדר נקודות:** לפי סדר השכבות, ואז לפי שם בעברית.
- **`focusPoint` (מהרשימה):** `setView` בזום של לפחות 1, בלי אנימציה, ואז הזזה של 22% מגובה המפה, כדי שהנקודה תישאר גלויה מעל הכרטיס.
- **חלונית (`Sheet`), לפי `mode`:**
  - `point`: סיכה; שם; `{תת-שכבה או שכבה}, {מערך}`; הערת דוגמה ("נקודה לדוגמה. המיקום והפרטים יוחלפו במידע אמיתי מהקב"ט.") או חלקית ("המיקום אמיתי. הפרטים יושלמו לפי המידע מהקב"ט."); תיאור; טבלת פרטים.
  - `list`: שם המערך, "נקודה אחת" או "N נקודות" ואז "בשכבות שנבחרו. לחיצה מראה את הנקודה במפה.", ורשימה לפי שכבה.
  - `areas`: "מעבר למערך", "השכבות שבחרתם נשמרות גם במערך הבא.", "כל האתר", וכל המערכים עם מספר נקודות או "אין עדיין נקודות".
- **התנהגות:** השכבות שנבחרו נשמרות במעבר בין מערכים. בחירה מחדש של שכבה מציגה אותה שלמה. "הכול" מאפס הסתרות.

> ⚠️ **מלכודת שנפתרה, לא לשבור:** אם יוצרים את המפה כשלמיכל אין גודל, הגודל 0 נשמר, ו-`fitBounds` נותן NaN ומפיל את המסך. לכן המפה נוצרת רק כשיש למיכל גודל, והתאמה נדחית (`pendingFit`) עד שהלשונית גלויה.

### 5.6 דיווחים (`src/features/reports`)

#### `types.ts`
`ReportType`, `AlarmMode`, `ALARM_MODES`, `ALARM_MODE_ORDER`, `REPORT_TYPES`, `TYPE_ORDER`, `ReportPhoto`, `Report`.

| סוג | שם | צבע | אייקון | תמונות | תיבת סימון | בחירת דריכה |
|---|---|---|---|---|---|---|
| `close` | סגירת שערים | `#2B74D0` | `lock` | כן | אזעקה נדרכה | כן |
| `open` | פתיחת שערים | `#1F8A50` | `unlock` | כן | אזעקה נוטרלה | לא |
| `patrol` | סיור | `#55687A` | `walk` | לא | — | לא |
| `incident` | אירוע חריג | `#D93A3F` | `alert` | כן | — | לא |
| `problem` | בעיה / תקלה | `#C9771A` | `wrench` | כן | — | לא |

**אפשרויות דריכה:** `full` דריכה מלאה, `house2` דרוכה לבית 2, `house1` דרוכה לבית 1.

#### `photos.ts`
`DraftPhoto` הוא `{blob, url, w, h}`. `compressPhoto(file)`: מקטין כך שהצד הארוך יהיה עד **1280** פיקסלים, ושומר JPEG באיכות **0.7**, ואם יוצא מעל **900KB** אז **0.55**, ואז **0.4**. אם גם זה גדול מדי, נכשל.

#### `data.ts`
| פונקציה | פעולה |
|---|---|
| `Draft`, `emptyDraft()` | `{type:null, note:'', alarm:false, alarmMode:null, photos:[]}` |
| `validateDraft(d)` | ראו ההודעות למטה |
| `photoPath(reportId, i)` | `` `reportPhotos/${reportId}-${i+1}` `` |
| `photoDoc(uid, reportId, blob)` | `{reportId, guardUid, data: Bytes}` |
| `loadPhoto(path)` | קורא ומחזיר `Blob` |
| `reportDoc(profile, r)` | בונה את המסמך, עם `createdAt` של השרת |
| `sendReport(profile, draft, checkItem?)` | ראו [הזרימה](#שליחת-דיווח). מחזיר `sent` או `queued` |
| `useShiftReports(from, to)` | מאזין לטווח `shift`, עם `pending` לפי `hasPendingWrites`. `null` בטעינה, `error` בשגיאה |
| `usePhotoUrls(paths, local?)` | כתובות לתמונות. `local` לתמונות מהתור |

**הודעות `validateDraft`:**
- `close` / `open` בלי תמונות: "צריך לצרף לפחות תמונה אחת של השערים."
- סוג עם `alarmModes`, סומן ולא נבחר: "צריך לבחור איך האזעקה נדרכה."
- `incident` בלי הערה: "צריך לכתוב מה קרה."
- `problem` בלי הערה: "צריך לכתוב מה הבעיה."

#### `outbox.ts` (תור בטלפון)
- **אחסון:** IndexedDB, מסד `pkh-outbox`, טבלה `reports`, והמפתח הוא מזהה הדיווח.
- **רשומה (`OutboxEntry`):** `id`, `guardUid`, `type`, `note`, `alarm`, `alarmMode?`, `photos[] {blob,w,h,uploaded}`, `shift`, `clientTime` (מספר), `checkItem?`.
- **חושף:** `useOutbox()` (ממוין לפי זמן; `refresh()` הפנימית מרעננת את העותק בזיכרון ומודיעה למאזינים), `enqueue`, `clearOutbox`, `isQueued`, `flushOutbox(profile)`.
- **`flushOutbox`:** בלי קליטה לא עושה כלום. רק ריצה אחת בכל רגע. שולח רק את הרשומות של המשתמש המחובר. כישלון של רשומה משאיר אותה בתור וממשיך לבאה.
- **`sendEntry`:**
  1. תמונה אחת בכל פעם, עם `setDoc` ומגבלה של דקה; מסמנת `uploaded` ושומרת בתור, כדי להמשיך מאותה נקודה.
  2. בודק מהשרת אם הדיווח כבר קיים (ניסיון קודם שנקטע).
  3. אם לא, batch של הדיווח והסימון, עם השעה המקורית ומגבלה של דקה.
  4. מוחק מהתור.

> ⚠️ **מלכודת שנפתרה:** בלי קליטה Firestore לא נכשל אלא מחכה בלי סוף. לכן `withTimeout` של 60 שניות על כל כתיבה בתור.

#### `ReportView.tsx`
- **מקבל:** `profile`, `preset?` (הטיפוס `ReportPreset`: `{type, n}`; `n` מתחלף בכל בקשה).
- **מצב:** `draft`, `err`, `busy`, ו-`template`, `checks`, `outbox` כדי לחשב משימה.
- **תצוגה, לפי הסדר:**
  1. "דיווח חדש", "השם שלך והשעה נרשמים אוטומטית."
  2. "סוג דיווח": רשת של שני טורים עם 5 כפתורים.
  3. אם הסוג תומך: "תמונות" (או "תמונות (רשות)" באירוע ובתקלה), תמונות קטנות עם ×, ו"הוספת תמונה".
  4. אם הסוג תומך: תיבת סימון. בסגירה עם סימון: 3 כפתורי רדיו של סוג הדריכה.
  5. אחרי בחירת סוג: שדה טקסט. כותרת: "מה הבעיה?" בתקלה, "הערה" באירוע, "הערה (רשות)" באחרים. טקסט עזר: "מה לא תקין ואיפה? (למשל: שער 2 לא נסגר עד הסוף)", "מה קרה ואיפה?", "משהו שכדאי לדעת?".
  6. שגיאה, ו"שליחת דיווח" / "שולח…".
- **פעולות:**
  - **`addPhotos`:** דוחס כל קובץ. כישלון: `toast('לא הצלחנו לטעון את התמונה')`.
  - **`send`:** `validateDraft`; `itemForReport`; `sendReport`; איפוס הטיוטה.
- **הודעות:** `queued`: "אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור". עם משימה: `הדיווח נשלח, "{משימה}" סומן בצ'ק ליסט`. אחרת: "הדיווח נשלח". כישלון שמירה: "לא הצלחנו לשמור את הדיווח. נסו שוב."
- **כיבוי הסימון:** ביטול "אזעקה נדרכה" מאפס את סוג הדריכה.
- **החלפת סוג (`withType`):** מאפסת את סימון האזעקה ואת סוג הדריכה. תמונות נשארות רק אם גם בסוג החדש יש תמונות; מעבר לסיור מוחק אותן. ההערה נשארת. `sendReport` מסנן שוב, למקרה שתמונה סיימה להידחס אחרי המעבר.

### 5.7 יומן (`src/features/log`)

#### `LogView.tsx`
- **מקבל:** `profile`.
- **מצב:** `night` (ברירת מחדל הלילה), `typeFilter`, `guardFilter`, `selected`, `open`.
- **נתונים:** `useShiftReports` לשבוע, ועוד רשומות מהתור של המשתמש שעוד לא הגיעו מהשרת (`fromOutbox`).
- **תצוגה:**
  1. "יומן משמרת", "יומן משותף לכל השומרים. כל יום בלוח הוא לילה אחד."
  2. "השבוע הקודם", `שבוע {טווח}`, "השבוע הבא" (לא פעיל בשבוע הנוכחי). דפדוף קדימה לא עובר את הלילה הנוכחי.
  3. לוח של 7 ימים, ראשון עד שבת: אות, תאריך, ומספר דיווחים (`–` אם 0, ריק בעתיד). עתידי לא לחיץ. הלילה עם מסגרת צהובה. הנבחר הפוך.
  4. "הלילה" או `לילה {אות}`, טווח תאריכים, ומספר.
  5. צ'יפים של סוג: "הכול" ו-5 הסוגים. צ'יפים של שומר, רק אם יש יותר משומר אחד באותו לילה: "כל השומרים" ושמות.
  6. רשימה ממוינת מהחדש לישן: סיכה, שם הסוג, שעה, הערה, ותגיות: "אני" או שם השומר, "תמונה אחת" / "N תמונות", תגית אזעקה (עם סוג הדריכה), "ממתין לשליחה".
- **הודעות ריקות:** "אין דיווחים שמתאימים לסינון."; `עדיין אין דיווחים הלילה. דיווח חדש נשלח מהלשונית "דיווח".`; "אין דיווחים בלילה הזה."; "טוען…"; "לא הצלחנו לטעון את היומן."
- **`ReportCard` (בחלונית):** סיכה, שם הסוג, `{שומר}, {תאריך} בשעה {שעה}`. אם הסוג תומך באזעקה: שורת סימון "כן" / "לא סומן", ו"סוג דריכה" אם יש. הערה, תמונות (לחיצה מגדילה ב-`PhotoViewer`).

### 5.8 צ'ק ליסט (`src/features/checklist`)

#### `types.ts`
`ItemLink`, `ChecklistItem {id,title,time,link}`, `Template`, `Check`, `DEFAULT_TEMPLATE`.

#### `shift.ts`
`SHIFT_HOURS` (`21:00–05:00`), `shiftKey(at?)`, `addNights(key,n)`, `shiftDates(key)` (למשל `7.10–8.10`; **להציג ב-LTR**), `weekStart(key)` (ראשון), `weekNights(start)`, `nightLabel(key)` (`{day:'ה׳', date:'8.10'}`).

#### `data.ts`
| פונקציה | פעולה |
|---|---|
| `useTemplate()` | מאזין ל-`checklist/main`; אם חסר, `DEFAULT_TEMPLATE` מיד |
| `saveTemplate(profile, items)` | `setDoc` |
| `useChecks(shift)` | מאזין; ממוין לפי זמן; `null` בטעינה, ריק בשגיאה |
| `doneByItem(checks)` | מפה של הסימון הראשון לכל משימה |
| `itemForReport(template, checks, pending, type)` | המשימה הראשונה מהסוג שלא בוצעה ולא ממתינה |
| `pendingItemIds(outbox, shift)` | משימות שמחכות בתור |
| `addCheck(batch, profile, shift, item, reportId?, time?)` | מוסיף סימון ל-batch |
| `markDone(profile, shift, item)` | סימון בלי דיווח; מחזיר `sent` / `queued` |

#### `ChecklistView.tsx`
- **מקבל:** `profile`, `onReport(type)`.
- **תצוגה:** "צ'ק ליסט משמרת" ("טוען…" בטעינה, "אין משימות ברשימה." אם ריק); לקב"ט "עריכת רשימה"; `לילה {טווח}, 21:00–05:00. בוצעו X מתוך Y.`; לקב"ט: "הלילה הקודם", "הלילה", "הלילה הבא".
- **לכל משימה:**
  - סיכה: `#23915A` עם `check` אם בוצעה; אחרת צבע הסוג, או `#8A97A3` עם `task`.
  - שם ושעה.
  - אם בוצעה: `{שומר}, {שעה}`, ותגיות "בוצע" ו"דרך דיווח".
  - אם בלילה הנוכחי, עם `close`/`open`: "מסתמן אוטומטית כשנשלח הדיווח."
  - אם ממתינה: "ממתין לשליחה".
  - בלילה קודם ולא בוצעה: תגית "לא בוצע".
- **כפתור (רק בלילה הנוכחי ולא בוצעה):** "לדיווח עם תמונות" קורא ל-`onReport`; "ביצעתי סיור" קורא ל-`sendReport` עם סיור; "סימון בוצע" קורא ל-`markDone`.
- **הודעות:** "אין קליטה. הסימון יישלח כשתחזור", "הסיור נרשם", "סומן כבוצע", "הסימון נכשל. נסו שוב."
- **משימות שהוסרו:** סימון למשימה שכבר לא ברשימה מוצג עם "הוסרה מהרשימה".

#### `TemplateEditor.tsx`
- **מקבל:** `profile`, `items`, `onDone`.
- **תצוגה:** "עריכת רשימה", "אותה רשימה לכל לילה. השעה היא להכוונה בלבד."
- **לכל משימה:** שם; שעה (`maxLength 5`); בחירה: "סימון בלבד", "סיור", "סגירת שערים", "פתיחת שערים"; "למעלה", "למטה", "הסרה".
- **פעולות:** "+ משימה" (מזהה `item-{time}{random}`), "שמירת הרשימה".
- **בדיקות:** "לכל משימה צריך שם."; שעה חייבת להתאים ל-`^([01]?\d|2[0-3]):[0-5]\d$`, או ריקה: "שעה בפורמט 21:30, או ריק."
- **הודעות:** "הרשימה נשמרה", "השמירה נכשלה. נסו שוב."

### 5.9 ניהול (`src/features/admin`)

#### `data.ts`
`useUsers()` (ממוין לפי שם; `null` / `error`), `useAudit(max=20)`.

#### `UsersView.tsx`
- **מקבל:** `me`.
- **תצוגה:** "שומרים", "+ רישום שומר", "רק מי שרשום כאן יכול להיכנס למערכת."; בטעינה "טוען…"; בשגיאה "לא הצלחנו לטעון את רשימת השומרים."; "פעילים (N)"; "לא פעילים (N)"; "שינויים אחרונים" (`{פעולה}: {יעד} (על ידי {מבצע})`, תאריך ושעה).
- **שמות פעולות:** רישום, עדכון פרטים, השבתה, הפעלה מחדש.
- **שורה:** עיגול ראשי תיבות, שם, תגיות: תפקיד, "אני", "לא פעיל".
- **הודעה:** `{שם} נרשם/ה`.

#### `UserSheets.tsx`
- **`RolePicker`:** שני כפתורים: שומר, קב"ט.
- **`AddUserForm`:** "רישום שומר", "מרגע הרישום אפשר להיכנס עם תעודת הזהות."; שם מלא; תעודת זהות (9); טלפון נייד (14, `050-1234567`); תפקיד; "רישום" / "רושם…". שגיאות: "יש להזין שם מלא." (פחות מ-2), "מספר תעודת הזהות לא תקין.", "מספר הנייד לא תקין (05X-XXXXXXX)."
- **`UserCard`:** ראשי תיבות, שם, `{תפקיד}` ו-`, לא פעיל`; ת.ז (נטען מ-`userPrivate`) וטלפון (קישור `tel:`, בתצוגה `050-1234567`, או "לא נרשם"); עריכת שם, טלפון ותפקיד; "שמירת שינויים" מוצג רק כשיש שינוי; "הפרטים נשמרו".
  - **השבתה:** "השבתה (חוסם גישה מיד)", לחיצה שנייה "לחצו שוב לאישור השבתה"; הודעה "המשתמש הושבת". הפעלה: "הפעלה מחדש"; "המשתמש הופעל מחדש".
  - **על עצמו:** "את התפקיד וההשבתה של עצמך משנה קב"ט אחר." ובורר התפקיד כבוי.
  - **טלפון ריק:** מותר בעריכה, ומוחק את השדה. ברישום חדש הוא חובה.

#### `RecordsView.tsx` (הלשונית "שכבות")
- **`RecordsView({me})`:** הודעות: "טוען…", "לא הצלחנו לטעון את הרשומות.", "המפה עוד לא נטענה למערכת."
- **`Records`, מצב:** `areaFilter`, `layerFilter` (ריק = הכול), `hiddenSubs`, `editing {layer, point, draft, step}`, `sheetOpen`, `err`, `busy`.
- **תצוגה:**
  1. "שכבות", "כל מה שיש בכל שכבה. מה שמוסיפים כאן מופיע מיד במפה אצל כולם."
  2. **"מערכים":** "כל האתר" וכל המערכים. בחירה אחת.
  3. **"שכבות":** "כל השכבות" וכל השכבות, עם נקודת צבע ומספר לפי המערך הנבחר. כמה בחירות.
  4. **"תתי-שכבה: {שם}":** `SubChips` לכל שכבה שנבחרה.
  5. לכל שכבה מוצגת: כותרת עם סיכה ו-`{שם} ({N})`; "+ הוספה"; קיבוץ לפי תת-שכבה ("ללא תת-שכבה" למה שנשאר); שורה: סיכה, שם, `{מערך} · {תיאור}`, תגית "לדוגמה". ריק: "אין עדיין רשומות." או "אין עדיין רשומות במערך הזה."
- **שמירה:** `savePoint`; `toast('אין קליטה. יישמר כשתחזור')` או `"{שם}" נשמר`; כישלון: "לא הצלחנו לשמור. נסו שוב."
- **`toPlace`:** `validateDraft`, ואז שלב `place`.
- **`saveWithoutMove`:** בעריכה בלי הזזה. **אם המערך השתנה, חייבים למקם מחדש.**
- **מחיקה:** `deletePoint`; `toast('אין קליטה. יימחק כשתחזור')` או `"{שם}" נמחק`; "לא הצלחנו למחוק. נסו שוב."
- **חזרה מהמפה:** שומרת את כל מה שמולא בטופס.

#### `PointForm.tsx`
- **`FIELDS` (פרטים לפי סוג, כולם רשות):**
  - `cabinet`, `hose`, `cart`, `cannon`: בדיקה אחרונה, בדיקה הבאה
  - `magnet`, `volume`, `laser`: אזור כיסוי, שיוך ללוח אזעקה
  - `cam`: סוג (מצלמה / שופר), כיסוי, מקליט ב
  - `smoke`: מחובר לרכזת, בדיקה אחרונה
  - `gate`: סוג, הפעלה, פתיחה בחירום ובהפסקת חשמל, מצלמה / אינטרקום
- **`emptyDraft(layer, areaId)`, `draftFromPoint(point, layer)`:** יוצרים טיוטה חדשה, או מנקודה קיימת.
- **`withFields`:** שומר ערכים שמולאו במעבר בין סוגים. פרטים שאינם של הסוג נשמרים אם יש בהם תוכן.
- **`validateDraft`:** "צריך לבחור סוג." (אם לשכבה יש תתי-שכבה), "צריך לבחור באיזה מערך זה נמצא.", "צריך לכתוב שם."
- **תצוגה:**
  - סיכת השכבה, "הוספה" או שם הנקודה, שם השכבה.
  - "סוג": רשת של כפתורים עם הסימון.
  - "מערך": צ'יפים.
  - "שם" (עד 100), "תיאור (רשות)" (עד 1000, "איפה בדיוק, ומה חשוב לדעת?").
  - שדות `FIELDS` (עד 300).
  - פרטים חופשיים: שם (עד 60), תוכן (עד 300), ×; "+ פרט נוסף".
- **כפתורים:** חדש: "המשך: סימון במפה". קיים: "שמירה" / "שומר…", "שינוי המיקום במפה", "מחיקה" ואז "לחצו שוב לאישור המחיקה".

#### `PlaceOnMap.tsx`
- **מקבל:** `data`, `layer`, `draft`, `point`, `busy`, `err`, `onBack`, `onSave(x,y)`.
- **תצוגה:** סרגל: `{שם} · {מערך}` והודעה; מפה; תחתית: שגיאה, "חזרה לטופס", "שמירה" / "שומר…".
- **מיקום התחלתי:** נקודה קיימת באותו מערך נשארת. אחרת אמצע המלבן התוחם של הפוליגון, או אמצע `focus` בשטח החיצוני.
- **מפה:** כמו ב-`MapView`, כולל מסכה ומסגרת. נקודות קיימות במערך מוצגות דהויות (`faint`) ולא לחיצות. הסמן גריר, עם מסגרת `sel`.
- **הזזה:** גרירה או לחיצה במפה. עיגול לשלמים, וחיתוך לגבולות התמונה.
- **הודעות:** "לחצו במפה במקום הנכון, או גררו את הסימון."; "אפשר להמשיך לדייק, ואז לשמור."; מחוץ לפוליגון, באדום: "הסימון מחוץ למערך. אפשר לשמור, אבל כדאי לבדוק."; "לא הצלחנו לטעון את המפה."
- **כלל:** נקודה חדשה, או שהוחלף לה המערך, לא נשמרת עד שהמיקום נבחר בפועל.

---

## 6. זרימות מקצה לקצה

### כניסה וניתוק

```mermaid
sequenceDiagram
  actor U as משתמש
  participant L as Login
  participant A as Auth
  participant S as useSession
  participant F as Firestore
  U->>L: ת.ז
  L->>L: normalizeIsraeliId
  L->>A: signIn(id@guards.invalid, pkh-id)
  A-->>S: onAuthStateChanged(user)
  S->>F: האזנה ל-users/uid
  alt active == true
    F-->>S: מסמך
    S-->>U: Shell
  else חסר או לא פעיל
    F-->>S: מסמך
    S->>S: signOutAndClear(הודעה)
    S-->>U: Login עם הודעה
  end
  Note over F,S: הקב"ט משבית: המסמך משתנה והמשתמש מתנתק מיד
```

### רישום שומר

```mermaid
sequenceDiagram
  participant O as קב"ט
  participant API as api.createUser
  participant H as מופע Firebase נפרד
  participant A as Auth
  participant F as Firestore
  O->>API: שם, ת.ז, טלפון, תפקיד
  API->>H: initializeApp(create-user-time)
  H->>A: createUser(email, password)
  alt כבר קיים
    H->>A: signIn(email, password)
  end
  A-->>API: uid
  API->>H: deleteApp
  API->>F: קריאת users/uid
  API->>F: batch: users + userPrivate + audit
```

### שליחת דיווח

```mermaid
flowchart TD
  A[שליחה] --> B{validateDraft}
  B -->|שגיאה| C[הודעה בטופס]
  B -->|תקין| D["itemForReport: משימה לסמן"]
  D --> E{יש תמונות?}
  E -->|לא| F["batch: report + check"]
  F --> G{יש קליטה?}
  G -->|לא| H["Firestore שומר: queued"]
  G -->|כן| I["ממתין לאישור: sent"]
  E -->|כן| J["enqueue ל-IndexedDB"]
  J --> K[flushOutbox]
  K --> L["תמונה אחת בכל פעם, מסמנת uploaded"]
  L --> M{הדיווח כבר קיים?}
  M -->|לא| N["batch: report + check, בשעה המקורית"]
  M -->|כן| O["מחיקה מהתור"]
  N --> O
  L -->|כישלון או דקה| P["נשאר בתור, ניסיון בפעם הבאה"]
```

**ניסיונות חוזרים:** בפתיחה, בחזרת קליטה, בחזרה לאפליקציה, וכל דקה.

### צ'ק ליסט

| סוג משימה | לחיצה | מה נכתב |
|---|---|---|
| `null` | "סימון בוצע" | `checks` |
| `patrol` | "ביצעתי סיור" | `reports` (סיור) + `checks` עם `reportId`, באותו batch |
| `close` / `open` | "לדיווח עם תמונות" פותח טופס | דיווח רגיל, והמשימה מסתמנת דרך `itemForReport` |

### הוספת נקודה

```mermaid
sequenceDiagram
  actor O as קב"ט
  participant R as Records
  participant P as PointForm
  participant M as PlaceOnMap
  participant F as Firestore
  participant G as מפה אצל כולם
  O->>R: "+ הוספה" בשכבה
  R->>P: טיוטה ריקה (מערך לפי הסינון)
  O->>P: סוג, מערך, שם, פרטים
  P->>R: המשך
  R->>R: validateDraft
  R->>M: שלב place
  O->>M: לחיצה או גרירה
  M->>R: onSave(x, y)
  R->>F: setDoc(points/id)
  F-->>G: עדכון בזמן אמת
```

### יציאה

`logout` (עם אזהרה אם יש תור) ← `signOut` ← `terminate(db)` ← מחיקת מטמון Firestore ← `clearOutbox` ← טעינה מחדש ← `Login`.

---

## 7. העיצוב המדויק

ה-CSS המלא כלשונו נמצא ב[נספח ב](#נספח-ב-globalcss-כלשונו), והאייקונים ב[נספח ג](#נספח-ג-אייקונים-כלשונם). פיקסל ב-CSS שווה ליחידה לוגית אחת ב-Flutter.

### צילומי מסך (טלפון, 375×812, נתוני בדיקה)

כהה:

| כניסה | דיווח | יומן | צ'ק ליסט |
|---|---|---|---|
| <img src="screens/login-dark.jpg" width="170"> | <img src="screens/report-dark.jpg" width="170"> | <img src="screens/log-dark.jpg" width="170"> | <img src="screens/checklist-dark.jpg" width="170"> |

| שכבות | טופס נקודה | שומרים |
|---|---|---|
| <img src="screens/layers-dark.jpg" width="170"> | <img src="screens/point-form-dark.jpg" width="170"> | <img src="screens/users-dark.jpg" width="170"> |

בהיר:

| דיווח | יומן | צ'ק ליסט | שכבות |
|---|---|---|---|
| <img src="screens/report-light.jpg" width="170"> | <img src="screens/log-light.jpg" width="170"> | <img src="screens/checklist-light.jpg" width="170"> | <img src="screens/layers-light.jpg" width="170"> |

מפה, כהה:

| כל האתר | מערך עם שכבות | כרטיס נקודה |
|---|---|---|
| <img src="screens/map-overview-dark.jpg" width="170"> | <img src="screens/map-area-dark.jpg" width="170"> | <img src="screens/map-point-card-dark.jpg" width="170"> |

| רשימת נקודות | מעבר למערך | שטח חיצוני |
|---|---|---|
| <img src="screens/map-list-dark.jpg" width="170"> | <img src="screens/map-areas-dark.jpg" width="170"> | <img src="screens/map-outdoor-dark.jpg" width="170"> |

מפה, בהיר:

| כל האתר | מערך עם שכבות | כרטיס נקודה |
|---|---|---|
| <img src="screens/map-overview-light.jpg" width="170"> | <img src="screens/map-area-light.jpg" width="170"> | <img src="screens/map-point-card-light.jpg" width="170"> |

| רשימת נקודות | שטח חיצוני, כל השכבות | מיקום נקודה |
|---|---|---|
| <img src="screens/map-list-light.jpg" width="170"> | <img src="screens/map-outdoor-light.jpg" width="170"> | <img src="screens/place-on-map-light.jpg" width="170"> |

**מסכים נוספים, כהה:**

| מיקום נקודה | עריכת נקודה (תחתית הטופס) | כרטיס דיווח |
|---|---|---|
| <img src="screens/place-on-map-dark.jpg" width="170"> | <img src="screens/point-edit-dark.jpg" width="170"> | <img src="screens/report-card-dark.jpg" width="170"> |

| עריכת צ'ק ליסט | כרטיס שומר | רישום שומר |
|---|---|---|
| <img src="screens/template-editor-dark.jpg" width="170"> | <img src="screens/user-card-dark.jpg" width="170"> | <img src="screens/add-user-dark.jpg" width="170"> |

**מסכים נוספים, בהיר:**

| כניסה | טופס נקודה | כרטיס דיווח |
|---|---|---|
| <img src="screens/login-light.jpg" width="170"> | <img src="screens/point-form-light.jpg" width="170"> | <img src="screens/report-card-light.jpg" width="170"> |

| עריכת צ'ק ליסט | שומרים |
|---|---|
| <img src="screens/template-editor-light.jpg" width="170"> | <img src="screens/users-light.jpg" width="170"> |

> ⚠️ צילומי המפה (`map-*`, `place-on-map-*`) מציגים את הצילום האמיתי של האתר ואת מערכת ה-Web. הם רפרנס לעיצוב בלבד: באפליקציה משתמשים בתמונה מדומה. מומלץ לא להעביר אותם הלאה בלי אישור הקב"ט. הנקודות בצילומים הן לדוגמה.

**שני דברים לשים לב:** בבנייה של ה-Web, בפתיחה חוזרת של מסך המיקום, התמונה הופיעה אצלנו בסביבת הבדיקה רק אחרי כמה שניות. לא נבדק בטלפון, ולא ידוע אם זו תקלה באפליקציה. המסגרת הכהה מעל ומתחת למפה בצילומים היא רקע המפה (`#2b3238`), כי התמונה רחבה יותר מגובהה.

### טוקנים של צבע

| טוקן | בהיר | כהה | שימוש |
|---|---|---|---|
| `--bg` | `#E9EDF0` | `#0E171F` | רקע המסך |
| `--surface` | `#FFFFFF` | `#16222D` | כרטיסים, כותרת, לשוניות |
| `--surface-2` | `#F4F6F8` | `#1D2B37` | תגיות, כפתור חזרה |
| `--ink` | `#14202A` | `#E6EDF2` | טקסט, צ'יפ נבחר |
| `--muted` | `#5A6977` | `#91A2B1` | טקסט משני |
| `--line` | `#D2D9DF` | `#2A3A47` | מסגרות |
| `--signal` | `#F2B705` | אותו דבר | כפתור ראשי, סימון לשונית, מיקוד |
| `--signal-ink` | `#1E1700` | אותו דבר | טקסט על כפתור ראשי |
| `--danger` | `#D93A3F` | אותו דבר | שגיאות, מחיקה |
| `--ok` | `#23915A` | אותו דבר | "בוצע" |

**`color-mix`, מחושב מראש** (ל-Flutter אין את הפונקציה):

| מחלקה | נוסחה | בהיר | כהה |
|---|---|---|---|
| `.demo-note` רקע | `--signal` 18% על `--surface` | `#FDF2D2` | `#3E3D26` |
| `.tag.ok` רקע | `--ok` 18% על `--surface` | `#D7EBE1` | `#183635` |
| `.tag.off` רקע | `--danger` 15% על `--surface` | `#F9E1E2` | `#332630` |

**צבעים קבועים:** רקע מפה `#2b3238`; רקע חלונית `rgba(5,12,18,.45)`; רקע תמונה מוגדלת `rgba(0,0,0,.92)`; `--shadow` בהיר `0 6px 24px rgba(10,25,40,.18)`, כהה `0 6px 24px rgba(0,0,0,.5)`.

### טיפוגרפיה

פונט **Rubik** (400, 500, 700), גיבוי `Segoe UI`, `Arial Hebrew`, `Arial`. בסיס **16px**, גובה שורה **1.5**.

| שימוש | גודל | משקל | צבע |
|---|---|---|---|
| כותרת כניסה | 26 | ברירת מחדל של `h1` | `ink` |
| `.section-title`, כותרת כרטיס | 20 | 700 / ברירת מחדל | `ink` |
| `.brand h1`, `.panel-row h2`, `.records-title` | 17 | 700 | `ink` |
| `.primary` | 17 | 700 | `signal-ink` |
| גוף, `.lead` | 16, 15 | 400 | `ink`, `muted` |
| `.chip`, `.ghost`, `.day`, `.filter-title`, `.panel-hint` | 14 | 400–500 | לפי ההקשר |
| לשונית | 13 (11.5 כשיש 6) | 400; נבחרת 500 | `muted`; נבחרת `ink` |
| `.tag`, ספירה בצ'יפ | 12 | 400 | `muted` |
| `.digits` | ירושה | ירושה | LTR, מרווח `.12em`, ספרות ברוחב קבוע |

### מידות עיקריות

| רכיב | מידות |
|---|---|
| מעטפת `#app` | עד רוחב 720, ממורכז |
| כותרת עליונה | `padding 12/16`, רווח 12, קו תחתון 1 |
| `.brand-mark` | 34×34, רדיוס 8, פסים ב-‎-45° של 7px, `signal` ו-`#1E1700` (56×56 ורדיוס 12 בכניסה וב-splash) |
| `.ghost` | רדיוס 8, `padding 6/12`, 14, מסגרת 1 |
| `.icon-btn` | `padding 5/8`, אייקון 20 |
| `.scroll` | `padding 16/16/32` |
| לשונית | `padding 10/4/12`, אייקון 22, רווח 3; סימון נבחרת: עליון, 3 גובה, 28% מכל צד, רדיוס תחתון 3, `signal` |
| `.chip` | רדיוס 999, `padding 7/14`, רווח 7, מסגרת 1; נקודה 10 |
| `.chips.subs .chip` | `padding 5/12`, 13 |
| `.primary` | רוחב מלא, רדיוס 12, `padding 15`, בלי מסגרת; כבוי שקיפות .45 |
| `.secondary` | רוחב מלא, רדיוס 12, `padding 13`, מסגרת 1, משקל 500 |
| שדה טקסט | רדיוס 12, `padding 12`, מסגרת 1; `textarea` גובה מינימלי 96 |
| `.field` | מרווח תחתון 18; תווית משקל 500, מרווח 8 |
| `.err` | `danger`, 14, `margin -8/0/14`, גובה מינימלי 1em |
| `.type-btn` | מסגרת 1.5, רדיוס 12, `padding 12`, רווח 10, משקל 500. נבחר: מסגרת `ink` וצל פנימי 1.5 |
| `.types`, `.roles` | 2 טורים, רווח 8 |
| `.entry` | רדיוס 12, `padding 12`, רווח 12, מרווח תחתון 8, מסגרת 1 |
| `.entry p` | 14, `muted`, שורה אחת עם `…` |
| `.tag` | 12, רדיוס 6, `padding 2/8`, רווח 6, מעל 6 |
| `.check` | `padding 14`, רווח 12, רדיוס 12, מסגרת 1; קלט 22×22 |
| `.check-group` | רווח 6, מעל 8, הזחה בתחילת השורה 16 |
| `.photos` | רשת של לפחות 86, רווח 8, יחס 1:1, רדיוס 10; × של 26 בפינה |
| `.add-photo` | מקווקו 2, רדיוס 10, אייקון 26, טקסט 13 |
| `.pin` | 30×30, עיגול, מסגרת לבנה 2, צל `0 2px 6px rgba(0,0,0,.45)`, אייקון 16 |
| `.pin.sel` | קו מיתאר `signal` 3 במרחק 2 |
| `.pin.ring` | רקע `fill`, טבעת פנימית `c` בעובי 5 |
| `.pin.faint` | שקיפות .5 |
| `.card-head .pin` | 40×40, אייקון 20; טבעת 7 |
| `.entry .pin` | 34×34, בלי מסגרת; טבעת 6 |
| `.sheet` | רוחב עד 720, גובה עד 82%, רדיוס עליון 18, `padding 8/20/24`, אנימציה 220ms `ease`; ידית 40×4 |
| `.toast` | מעל התחתית 84, ממורכז, רדיוס 999, `padding 10/18`, רקע `ink`, טקסט `surface`, משקל 500 |
| `.avatar` | 34×34, עיגול, מסגרת 1, `surface-2`, 14 משקל 700 (40 ו-16 בכרטיס) |
| `.week` | 7 טורים, רווח 6; כפתור רדיוס 12, `padding 8/0/6`; הלילה מסגרת `signal`; נבחר רקע `ink` |
| `.map-panel` | `padding 10/12`, רווח 8, קו תחתון |
| `.panel-row` | גובה מינימלי 38, רווח 8 |
| `.filter-title` | 14, 500, `muted`, קו עליון, `padding-top 12`, מרווח תחתון 8 |
| `.records-layer` | מעל 22, `padding-top 14`, קו עליון |
| `.edit-item` | רדיוס 12, `padding 12`, רקע `surface-2`, רווח 10; שדה שעה 84 |

### סדר שכבות (z-index)

מפה ← סרגל מפה 2 ← רקע חלונית 1000 ← חלונית 1001 ← תמונה מוגדלת 1100 ← הודעה 1200.

### RTL

- כל הממשק מימין לשמאל. `padding-inline-start` הופך ל-`EdgeInsetsDirectional`.
- **נשארים LTR:** המפה עצמה, ת.ז וטלפון (`.digits`), שעות, וטווחי תאריכים (עטופים ב-`<bdi dir="ltr">`).
- ה-× על תמונה בפינה **שמאלית** עליונה (פיזית), וכפתורי הזום בפינה שמאלית למטה.

### תוויות נגישות (לא נראות על המסך)

ב-Flutter אלה ערכי `Semantics` או `tooltip`:

| איפה | תוויות |
|---|---|
| `ThemeToggle` | מעבר למצב בהיר, מעבר למצב כהה (`title`: מצב בהיר, מצב כהה) |
| מפה | הגדלה, הקטנה, התאמה למסך, חזרה לכל האתר, `{מערך}, מעבר למערך אחר`, בחירת שכבות, בחירת מערך |
| `SubChips` | `תתי-שכבה של {שכבה}` |
| `ReportView` | הסרת תמונה, `תמונה {n}` |
| `LogView` | בחירת לילה, סינון לפי סוג, סינון לפי שומר, `לילה {טווח}, {מספר דיווחים}`, תמונה מוגדלת |
| `ChecklistView` | בחירת לילה |
| `TemplateEditor` | שם המשימה, שעה, איך מסמנים, העברה למעלה, העברה למטה |
| `Records`, `PointForm` | סינון לפי מערך, סינון לפי שכבה, בחירת מערך, שם הפרט, תוכן הפרט, הסרת הפרט |

### קלאסים ואייקונים שלא בשימוש

ב-CSS נשארו מהאב-טיפוס `.map-bar`, `.area-head`, `.hint`, והאייקונים `exit` ו-`bolt` כבר לא בשימוש. אין צורך להעביר אותם.

---

## 8. מיפוי ל-Flutter

💡 כל החלק הזה הוא הצעה. לא נכתב ולא הורץ קוד Flutter. כדאי לאמת חבילות בגרסאות העדכניות.

### חבילות

| צורך | נוכחי | חבילה מוצעת |
|---|---|---|
| Firebase | `firebase` | `firebase_core`, `firebase_auth`, `cloud_firestore` |
| מפה | Leaflet | `flutter_map` + `latlong2`, או `InteractiveViewer` עם `CustomPaint` |
| ניהול מצב | React hooks | `flutter_riverpod` (או `provider`, לפי דרישות הקורס) |
| תור מקומי | idb-keyval | `drift` / `hive` + `path_provider` |
| תמונות | input + canvas | `image_picker` + `flutter_image_compress` או `image` |
| קליטה | `navigator.onLine` | `connectivity_plus` |
| העדפות | `localStorage` | `shared_preferences` |
| אייקונים | SVG | `flutter_svg` |
| טלפון | `tel:` | `url_launcher` |
| עברית | `lang`, `dir` | `flutter_localizations`, `Directionality`, `intl` |

### מקבילות ב-API של Firestore

| JS | Dart |
|---|---|
| `onSnapshot(ref, cb)` | `ref.snapshots().listen(cb)` |
| `{ includeMetadataChanges: true }` | `snapshots(includeMetadataChanges: true)` |
| `snap.metadata.fromCache` | `snap.metadata.isFromCache` |
| `d.metadata.hasPendingWrites` | `d.metadata.hasPendingWrites` |
| `getDocFromCache(ref)` | `ref.get(GetOptions(source: Source.cache))` |
| `getDocFromServer(ref)` | `ref.get(GetOptions(source: Source.server))` |
| `serverTimestamp()` | `FieldValue.serverTimestamp()` |
| `deleteField()` | `FieldValue.delete()` |
| `Bytes` | `Blob(Uint8List)` |
| `Timestamp.fromDate(d)` | `Timestamp.fromDate(d)` |
| `doc(collection(db,'x'))` | `db.collection('x').doc()` (מזהה 20 תווים, כמו שה-Rules דורשים) |
| `writeBatch(db)` | `db.batch()` |
| `{merge:true}` | `SetOptions(merge: true)` |
| `terminate`, `clearIndexedDbPersistence` | `db.terminate()`, `db.clearPersistence()` |

### מקבילות ב-React

| React | Flutter |
|---|---|
| `useSession`, `useMapData` וכו' | `StreamProvider` / `StreamBuilder` |
| `useState` במסך | `ConsumerStatefulWidget` |
| `display:none` בין לשוניות | `IndexedStack` |
| `Sheet` | `showModalBottomSheet` |
| `ErrorBoundary` | `ErrorWidget.builder` |
| `dangerouslySetInnerHTML` לאייקון | `SvgPicture.string` |
| `location.reload()` ביציאה | ניווט למסך הכניסה, וקריאה מחדש של השירותים (`db.terminate` משאיר מופע סגור) |

### מבנה תיקיות מוצע (אותה חלוקה)

```
lib/
├─ main.dart
├─ app/            # app.dart, shell.dart, theme_toggle.dart
├─ core/
│  ├─ theme/       # tokens.dart, app_theme.dart (בהיר + כהה)
│  ├─ widgets/     # app_sheet, toast, pin, chip, entry_card, photo_viewer
│  └─ utils/       # ids.dart, format.dart, online.dart
├─ features/
│  ├─ auth/        # login_screen, session_provider
│  ├─ map/         # map_screen, map_repository, sub_chips, models
│  ├─ reports/     # report_screen, report_repository, outbox, photos, models
│  ├─ log/         # log_screen, report_card
│  ├─ checklist/   # checklist_screen, template_editor, checklist_repository, shift
│  └─ admin/       # users_screen, user_sheets, records_screen, point_form, place_on_map, user_api
└─ firebase_options.dart
```

### מלכודות צפויות ב-Flutter

| מלכודת | למה | מה לעשות |
|---|---|---|
| **קואורדינטות במפה** | `latlong2` עשוי לאכוף טווחי קו רוחב ואורך (±90, ±180), והפיקסלים שלנו גדולים מהם | לאמת בניסיון ראשון. אם זה נאכף: לחלק בקנה מידה בפונקציית המרה אחת, או להשתמש ב-`InteractiveViewer` |
| **מופע Firebase שני** | `inMemoryPersistence` קיים רק ב-Web | `Firebase.initializeApp(name:...)` עם `FirebaseAuth.instanceFor`; `signOut` ו-`delete` בסוף |
| **בלי קליטה** | Firestore מחכה בלי סוף, גם ב-Dart | לא לעשות `await` על כתיבה כשאין קליטה; `timeout` של דקה בתור |
| **מסמך חסר** | בלי `includeMetadataChanges` האישור מהשרת לא מגיע | לשמור על אותה לוגיקה |
| **תמונה מעל 1MB** | Firestore דוחה | לשמור על 1280 והאיכויות, ולבדוק גודל |
| **זיהוי קליטה** | `connectivity_plus` מדווח על רשת, לא על אינטרנט בפועל | ה-`timeout` בתור הוא ההגנה האמיתית |
| **תמונות בזיכרון** | תמונות רבות ב-Bytes כבדות | `cacheWidth` בתמונות קטנות |
| **תלות דו-כיוונית** | `reports` ו-`checklist` תלויים זה בזה | אפשר ב-Dart, אבל עדיף `repositories` נפרדים |
| **אמולטור אנדרואיד** | `127.0.0.1` הוא המכשיר עצמו | `10.0.2.2`, ואיפשור HTTP בפיתוח |
| **איפוס אחרי יציאה** | ב-Web הדף נטען מחדש ומאפס הכול | לאפס ידנית את כל המצב וה-providers |
| **`color-mix`, `inset`** | אין מקבילה ישירה | צבעים מחושבים מראש; `Stack` או `Border` לטבעת של `.pin.ring` |

### תאימות עם המערכת הקיימת

אם גרסת ה-Flutter מתחברת לאותו פרויקט Firebase, היא חייבת לשמור בדיוק על: גזירת אימייל וסיסמה, שמות שדות, ערכי `type`, `alarmMode`, `link`, `action`, פורמט `shift`, נתיבי התמונות, ושליחת `alarmMode: null`. ה-Rules ידחו כל חריגה.

---

## 9. תקלות ידועות במערכת הנוכחית

**לא כדאי להעתיק אותן ל-Flutter.** מה שמסומן "תוקן" כבר עובד נכון במערכת הנוכחית, ויש לשמור על ההתנהגות המתוקנת.

| # | חומרה | תקלה | מקור | מצב |
|---|---|---|---|---|
| 1 | **גבוהה** | **דיווח נתקע לתמיד (תוקן).** בוחרים "סגירת שערים", מוסיפים תמונה, עוברים ל"סיור", ושולחים. התמונה נשארת בטיוטה אף שהשדה מוסתר, הדיווח נכנס לתור, וה-Rules דוחים אותו (סיור חייב 0 תמונות). בתור הוא נשאר "ממתין לשליחה" לתמיד, והמשתמש רואה "אין קליטה". הדיווח לא מגיע ליומן | `ReportView.withType`, `sendReport` | 🧪 תוקן ונבדק. דיווח שכבר נתקע בטלפון לא מטופל, ראו תקלה 3 |
| 2 | **גבוהה** | **בטיחות מחיקה (תוקן).** לוחצים "מחיקה" פעם אחת, סוגרים את החלונית, ופותחים שוב את אותה נקודה: הכפתור כבר במצב "לחצו שוב לאישור". לחיצה אחת מוחקת. אותה בעיה הייתה גם בהשבתת משתמש ב-`UserCard`. **ב-Flutter:** החלונית נבנית מחדש בכל פתיחה, ואישור לא נשמר אחרי סגירה | `Records`, `UsersView` | 🧪 תוקן ונבדק |
| 3 | בינונית | **אין טיפול בכישלון קבוע בתור.** כל דחייה נחשבת כמו בעיית קליטה, ואין דרך למשתמש לראות שהדיווח נדחה או למחוק אותו. זה הגורם העמוק של תקלה 1 | `outbox.flushOutbox` | מקריאת קוד |
| 4 | בינונית | **המסנן נתקע ביומן.** בוחרים שומר בלילה עם שני שומרים, ועוברים ללילה עם שומר אחד: הצ'יפים מוסתרים, המסנן עדיין פעיל, ואין דרך לבטל אותו | `LogView.guardFilter` | מקריאת קוד |
| 5 | בינונית | **שמירת רשימה בלי קליטה.** `saveTemplate` ממתין בלי הגבלה, והכפתור נשאר "שומר…" | `TemplateEditor`, `saveTemplate` | מקריאת קוד |
| 6 | נמוכה | **סימון האזעקה עובר בין סוגים (תוקן).** מסמנים "אזעקה נדרכה" בסגירה, ועוברים לפתיחה: "אזעקה נוטרלה" כבר מסומן | `ReportView.withType` | 🧪 תוקן ונבדק |
| 7 | נמוכה | **הודעה מטעה בשכבות.** מסתירים את כל תתי-השכבה ומופיע "אין עדיין רשומות", אף שיש | `Records` | מקריאת קוד |
| 8 | נמוכה | **תת-שכבה לא נבדקת בשרת.** `validPoint` לא בודק ש-`subId` שייך לשכבה | `firestore.rules` | מקריאת קוד |

**פערים מול התיעוד הקיים:**

- `CLAUDE.md` אומר שנרשם מי "איפס" משתמש, אבל אין פעולת איפוס במערכת.
- `CLAUDE.md` אומר שהקב"ט מנהל את רשימת השכבות. בפועל הוא מנהל את הנקודות, והשכבות עצמן מוגדרות ב-`seed-map.mjs`.
- אין רישום מלא של שינויים בנקודות, רק מי עדכן לאחרונה ומתי.
- תמונות דיווחים: עדיין אין מחיקה של תמונות ישנות, ומשך השמירה לא נקבע.

---

## 10. סדר עבודה ובדיקת שוויון

### החלטות שצריך לקבל לפני שמתחילים

| החלטה | אפשרויות | הערה |
|---|---|---|
| פלטפורמה | אנדרואיד / גם iOS / גם Web | iOS דורש Mac. ב-Web צריך גם את חלקי ה-PWA |
| פרויקט Firebase | נפרד עם נתוני דוגמה / אותו פרויקט | **נפרד, עם נתונים מדומים** (הוחלט) |
| ניהול מצב | Riverpod / Provider / אחר | לפי דרישות הקורס |
| מפה | `flutter_map` / `InteractiveViewer` | לפי ניסיון קצר בשלב 2 |
| תקלות | לתקן תוך כדי / להשאיר | תקלות 1, 2 ו-6 כבר תוקנו. 3, 4, 5, 7 ו-8 עדיין פתוחות |

### איפה הקוד החדש

**פרויקט נפרד לגמרי (החלטת המשתמש):** `C:\dev\guards-security-system`, ב-repository `kamaltareef/guards-security-system`. `firestore.rules` כבר הועתק לכאן.

### סדר מומלץ

| שלב | מה בונים | איך יודעים שסיימנו |
|---|---|---|
| 1 | פרויקט, Firebase, RTL, עיצוב (טוקנים, בהיר/כהה, פונט), קומפוננטות בסיס | מסך דוגמה זהה לצילומים בשני המצבים |
| 2 | כניסה, `useSession`, ניתוק | כניסה עם `000000018`; השבתה מנתקת מיד |
| 3 | **מפה: ניסיון ראשון** (תמונה, פוליגון, סיכה, גרירה) | עובד על מכשיר אמיתי. **זה החלק המסוכן, ולכן מוקדם** |
| 4 | מפה מלאה, עם תתי-שכבה, רשימה וכרטיס | כל סעיף 5.5 |
| 5 | דיווחים, כולל תמונות ותור | דיווח בלי קליטה מגיע אחרי שחוזרת קליטה |
| 6 | יומן | לוח, סינון, ותמונות |
| 7 | צ'ק ליסט ועורך | שלושת סוגי הסימון |
| 8 | שכבות ו-`PlaceOnMap` | הוספה מופיעה במפה של מכשיר אחר |
| 9 | שומרים | רישום, עריכה, השבתה, יומן שינויים |

### בדיקת שוויון מול המערכת הנוכחית

**כניסה**
- [ ] ת.ז לא תקינה, לא רשומה, ותקינה
- [ ] החיבור נשמר אחרי סגירת האפליקציה
- [ ] הקב"ט משבית משתמש מחובר: מנותק מיד עם הודעה

**מפה**
- [ ] כל מערך נפתח מהמפה ומהצ'יפ
- [ ] בבורר רק שכבות שיש בהן נקודות במערך
- [ ] תתי-שכבה מוסתרות ומוצגות; ארון וגלגלון בסימון הנכון
- [ ] "רשימה" מקרבת ופותחת כרטיס; "התאמה למסך" עובד
- [ ] המפה נפתחת בלי קליטה אחרי טעינה ראשונה

**דיווחים**
- [ ] כל 5 הסוגים, עם כל הודעות השגיאה
- [ ] סגירה עם אזעקה חייבת סוג דריכה
- [ ] מעבר מסגירה עם תמונה לסיור: התמונה נמחקת, והדיווח נשלח ומגיע ליומן
- [ ] מעבר בין סגירה לפתיחה: סימון האזעקה מתאפס
- [ ] תמונה גדולה נדחסת מתחת ל-1MB
- [ ] בלי קליטה: נשמר, "ממתין לשליחה", נשלח כשחוזרת קליטה, ושומר את השעה המקורית
- [ ] שליחה שנקטעה באמצע ממשיכה מאותה תמונה

**יומן וצ'ק ליסט**
- [ ] שני מכשירים רואים זה את זה בזמן אמת
- [ ] דיווח ב-02:00 שייך ללילה הקודם
- [ ] לילות עתידיים לא לחיצים
- [ ] סגירה מסמנת את המשימה אוטומטית; "ביצעתי סיור" נרשם גם ביומן
- [ ] קב"ט רואה לילות קודמים ו"לא בוצע"; משימה שהוסרה עדיין מוצגת

**שכבות ושומרים**
- [ ] שומר לא רואה לשוניות קב"ט, וגם ניסיון כתיבה ישיר נדחה
- [ ] נקודה חדשה חייבת מיקום; החלפת מערך מחייבת מיקום מחדש
- [ ] שומר רואה נקודה חדשה בלי לרענן
- [ ] מחיקה והשבתה: אחרי סגירה ופתיחה מחדש צריך שוב שתי לחיצות
- [ ] הקב"ט נשאר מחובר אחרי רישום שומר
- [ ] כל פעולה על משתמש מופיעה ב"שינויים אחרונים"

**עיצוב**
- [ ] כל מסך מול הצילום, בהיר וכהה
- [ ] RTL מלא; ת.ז, שעות וטווחי תאריכים ב-LTR
- [ ] יציאה מוחקת מטמון ותור

---

## 11. נספחים

הנספחים נוצרו אוטומטית מהקוד.

</div>

### נספח א: גרף הייבוא המלא

<div dir="rtl">

כל קובץ, מה הוא מייבא (עם שמות), מי משתמש בו, ואיזו ספרייה חיצונית הוא מייבא.

| קובץ | מייבא מהמערכת | בשימוש על ידי | ספריות חיצוניות |
|---|---|---|---|
| `app/App.tsx` | `components/Toast.tsx`: { Toaster }<br>`features/auth/Login.tsx`: { Login }<br>`features/auth/session.ts`: { useSession }<br>`app/Shell.tsx`: { Shell } | `main.tsx` | — |
| `app/PwaControls.tsx` | `components/Sheet.tsx`: { Sheet }<br>`app/pwa.ts`: { applyUpdate, promptInstall, useInstallState, useNeedRefresh } | `app/Shell.tsx` | `react`: { useCallback, useState } |
| `app/Shell.tsx` | `components/ErrorBoundary.tsx`: { ErrorBoundary }<br>`features/admin/RecordsView.tsx`: { RecordsView }<br>`features/admin/UsersView.tsx`: { UsersView }<br>`features/auth/session.ts`: { signOutAndClear }<br>`features/checklist/ChecklistView.tsx`: { ChecklistView }<br>`features/log/LogView.tsx`: { LogView }<br>`features/map/MapView.tsx`: { MapView }<br>`features/reports/outbox.ts`: { flushOutbox, useOutbox }<br>`features/reports/ReportView.tsx`: { ReportView, ReportPreset }<br>`lib/online.ts`: { useOnline }<br>`lib/types.ts`: { ROLE_NAMES, Profile }<br>`app/PwaControls.tsx`: { PwaControls }<br>`app/ThemeToggle.tsx`: { ThemeToggle } | `app/App.tsx` | `react`: { useEffect, useState, CSSProperties, ReactNode } |
| `app/ThemeToggle.tsx` | `lib/theme.ts`: { useTheme } | `app/Shell.tsx` | — |
| `app/pwa.ts` | — | `app/PwaControls.tsx`<br>`features/auth/Login.tsx`<br>`main.tsx` | `react`: { useSyncExternalStore }<br>`virtual:pwa-register`: { registerSW } |
| `components/ErrorBoundary.tsx` | — | `app/Shell.tsx` | `react`: { Component, ReactNode } |
| `components/PhotoViewer.tsx` | — | `features/log/LogView.tsx` | `react`: { useEffect } |
| `components/Sheet.tsx` | — | `app/PwaControls.tsx`<br>`features/admin/RecordsView.tsx`<br>`features/admin/UsersView.tsx`<br>`features/checklist/ChecklistView.tsx`<br>`features/log/LogView.tsx`<br>`features/map/MapView.tsx` | `react`: { useEffect, ReactNode } |
| `components/Toast.tsx` | — | `app/App.tsx`<br>`features/admin/RecordsView.tsx`<br>`features/admin/UserSheets.tsx`<br>`features/admin/UsersView.tsx`<br>`features/checklist/ChecklistView.tsx`<br>`features/checklist/TemplateEditor.tsx`<br>`features/reports/ReportView.tsx` | `react`: { useEffect, useState } |
| `components/icons.tsx` | — | `features/admin/PlaceOnMap.tsx`<br>`features/admin/PointForm.tsx`<br>`features/admin/RecordsView.tsx`<br>`features/checklist/ChecklistView.tsx`<br>`features/log/LogView.tsx`<br>`features/map/MapView.tsx`<br>`features/reports/ReportView.tsx` | `react`: { CSSProperties } |
| `features/admin/PlaceOnMap.tsx` | `components/icons.tsx`: 'leaflet/dist/leaflet.css'; import { pinHTML }<br>`features/map/data.ts`: { markerOf, useMapImage, PointDraft }<br>`features/map/types.ts`: { Layer, MapData, MapPoint, XY } | `features/admin/RecordsView.tsx` | `react`: { useEffect, useRef, useState }<br>`leaflet`: L |
| `features/admin/PointForm.tsx` | `components/icons.tsx`: { Pin }<br>`features/map/data.ts`: { PointDraft as Draft }<br>`features/map/types.ts`: { Area, Layer, MapPoint } | `features/admin/RecordsView.tsx` | `react`: { useState } |
| `features/admin/RecordsView.tsx` | `components/icons.tsx`: { Pin }<br>`components/Sheet.tsx`: { Sheet }<br>`components/Toast.tsx`: { toast }<br>`lib/types.ts`: { Profile }<br>`features/map/data.ts`: { deletePoint, markerOf, savePoint, useMapData }<br>`features/map/SubChips.tsx`: { showWhole, SubChips, toggleHidden }<br>`features/map/types.ts`: { Layer, MapData, MapPoint }<br>`features/admin/PointForm.tsx`: { emptyDraft, draftFromPoint, PointForm, validateDraft, PointDraft }<br>`features/admin/PlaceOnMap.tsx`: { PlaceOnMap } | `app/Shell.tsx` | `react`: { useCallback, useMemo, useState, CSSProperties } |
| `features/admin/UserSheets.tsx` | `components/Toast.tsx`: { toast }<br>`lib/api.ts`: { createUser, errorMessage, setUserActive, updateUser }<br>`lib/firebase.ts`: { db }<br>`lib/format.ts`: { initials }<br>`lib/ids.ts`: { normalizeIsraeliId, normalizeIsraeliMobile }<br>`lib/types.ts`: { ROLE_NAMES, Profile, Role } | `features/admin/UsersView.tsx` | `react`: { useEffect, useState, FormEvent }<br>`firebase/firestore`: { doc, getDoc } |
| `features/admin/UsersView.tsx` | `components/Sheet.tsx`: { Sheet }<br>`lib/format.ts`: { fmtDate, fmtTime, initials }<br>`lib/types.ts`: { ROLE_NAMES, AuditAction, Profile }<br>`components/Toast.tsx`: { toast }<br>`features/admin/UserSheets.tsx`: { AddUserForm, UserCard }<br>`features/admin/data.ts`: { useAudit, useUsers } | `app/Shell.tsx` | `react`: { useCallback, useState } |
| `features/admin/data.ts` | `lib/firebase.ts`: { db }<br>`lib/types.ts`: { AuditEntry, Profile }<br>`features/auth/session.ts`: { toProfile } | `features/admin/UsersView.tsx` | `react`: { useEffect, useState }<br>`firebase/firestore`: { collection, limit, onSnapshot, orderBy, query } |
| `features/auth/Login.tsx` | `app/pwa.ts`: { applyUpdate, useNeedRefresh }<br>`lib/firebase.ts`: { auth }<br>`lib/api.ts`: { errorMessage }<br>`lib/ids.ts`: { idToEmail, idToPassword, normalizeIsraeliId }<br>`features/auth/session.ts`: { takeNotice } | `app/App.tsx` | `react`: { useEffect, useState, FormEvent }<br>`firebase/auth`: { signInWithEmailAndPassword } |
| `features/auth/session.ts` | `lib/firebase.ts`: { auth, db }<br>`lib/types.ts`: { Profile }<br>`features/reports/outbox.ts`: { clearOutbox } | `app/App.tsx`<br>`app/Shell.tsx`<br>`features/admin/data.ts`<br>`features/auth/Login.tsx` | `react`: { useEffect, useState }<br>`firebase/auth`: { onAuthStateChanged, signOut }<br>`firebase/firestore`: { clearIndexedDbPersistence, doc, onSnapshot, terminate, DocumentData } |
| `features/checklist/ChecklistView.tsx` | `components/icons.tsx`: { Pin }<br>`components/Sheet.tsx`: { Sheet }<br>`components/Toast.tsx`: { toast }<br>`lib/format.ts`: { fmtTime }<br>`lib/types.ts`: { Profile }<br>`features/reports/data.ts`: { emptyDraft, sendReport }<br>`features/reports/outbox.ts`: { useOutbox }<br>`features/reports/types.ts`: { REPORT_TYPES, ReportType }<br>`features/checklist/data.ts`: { doneByItem, markDone, pendingItemIds, useChecks, useTemplate }<br>`features/checklist/shift.ts`: { addNights, SHIFT_HOURS, shiftDates, shiftKey }<br>`features/checklist/TemplateEditor.tsx`: { TemplateEditor }<br>`features/checklist/types.ts`: { ChecklistItem } | `app/Shell.tsx` | `react`: { useCallback, useState } |
| `features/checklist/TemplateEditor.tsx` | `components/Toast.tsx`: { toast }<br>`lib/types.ts`: { Profile }<br>`features/reports/types.ts`: { REPORT_TYPES }<br>`features/checklist/data.ts`: { saveTemplate }<br>`features/checklist/types.ts`: { ChecklistItem, ItemLink } | `features/checklist/ChecklistView.tsx` | `react`: { useState, CSSProperties } |
| `features/checklist/data.ts` | `lib/firebase.ts`: { db }<br>`lib/types.ts`: { Profile }<br>`features/reports/types.ts`: { ReportType }<br>`features/checklist/types.ts`: { DEFAULT_TEMPLATE, Check, ChecklistItem, Template } | `features/checklist/ChecklistView.tsx`<br>`features/checklist/TemplateEditor.tsx`<br>`features/reports/ReportView.tsx`<br>`features/reports/data.ts`<br>`features/reports/outbox.ts` | `react`: { useEffect, useState }<br>`firebase/firestore`: { collection, doc, onSnapshot, query, serverTimestamp, setDoc, Timestamp, where, writeBatch, WriteBatch, } |
| `features/checklist/shift.ts` | — | `features/checklist/ChecklistView.tsx`<br>`features/log/LogView.tsx`<br>`features/reports/ReportView.tsx`<br>`features/reports/data.ts` | — |
| `features/checklist/types.ts` | `features/reports/types.ts`: { ReportType } | `features/checklist/ChecklistView.tsx`<br>`features/checklist/TemplateEditor.tsx`<br>`features/checklist/data.ts`<br>`features/reports/data.ts`<br>`features/reports/outbox.ts` | — |
| `features/log/LogView.tsx` | `components/icons.tsx`: { Pin }<br>`components/PhotoViewer.tsx`: { PhotoViewer }<br>`components/Sheet.tsx`: { Sheet }<br>`lib/format.ts`: { fmtDate, fmtTime }<br>`lib/types.ts`: { Profile }<br>`features/checklist/shift.ts`: { addNights, nightLabel, shiftDates, shiftKey, weekNights, weekStart }<br>`features/reports/data.ts`: { usePhotoUrls, useShiftReports }<br>`features/reports/outbox.ts`: { useOutbox, OutboxEntry }<br>`features/reports/types.ts`: { ALARM_MODES, REPORT_TYPES, TYPE_ORDER, Report, ReportType } | `app/Shell.tsx` | `react`: { useCallback, useState, CSSProperties } |
| `features/map/MapView.tsx` | `components/Sheet.tsx`: 'leaflet/dist/leaflet.css'; import { Sheet }<br>`components/icons.tsx`: { Pin, pinHTML }<br>`features/map/data.ts`: { markerOf, useMapData, useMapImage }<br>`features/map/SubChips.tsx`: { showWhole, SubChips, toggleHidden }<br>`features/map/types.ts`: { Area, MapData, MapPoint, SubLayer, XY } | `app/Shell.tsx` | `react`: { Fragment, useCallback, useEffect, useRef, useState, CSSProperties, ReactNode }<br>`leaflet`: L |
| `features/map/SubChips.tsx` | `features/map/types.ts`: { Layer, MapPoint, SubLayer } | `features/admin/RecordsView.tsx`<br>`features/map/MapView.tsx` | `react`: { CSSProperties } |
| `features/map/data.ts` | `lib/firebase.ts`: { db }<br>`lib/types.ts`: { Profile }<br>`features/map/types.ts`: { Area, Layer, MapData, MapPoint, SiteMap } | `features/admin/PlaceOnMap.tsx`<br>`features/admin/PointForm.tsx`<br>`features/admin/RecordsView.tsx`<br>`features/map/MapView.tsx` | `react`: { useEffect, useState }<br>`firebase/firestore`: { collection, deleteDoc, doc, getDocFromCache, getDocFromServer, onSnapshot, serverTimestamp, setDoc, Bytes, DocumentData, } |
| `features/map/types.ts` | — | `features/admin/PlaceOnMap.tsx`<br>`features/admin/PointForm.tsx`<br>`features/admin/RecordsView.tsx`<br>`features/map/MapView.tsx`<br>`features/map/SubChips.tsx`<br>`features/map/data.ts` | — |
| `features/reports/ReportView.tsx` | `components/icons.tsx`: { Pin }<br>`components/Toast.tsx`: { toast }<br>`lib/types.ts`: { Profile }<br>`features/checklist/data.ts`: { itemForReport, pendingItemIds, useChecks, useTemplate }<br>`features/checklist/shift.ts`: { shiftKey }<br>`features/reports/data.ts`: { emptyDraft, sendReport, validateDraft, Draft }<br>`features/reports/outbox.ts`: { useOutbox }<br>`features/reports/photos.ts`: { compressPhoto }<br>`features/reports/types.ts`: { ALARM_MODE_ORDER, ALARM_MODES, REPORT_TYPES, TYPE_ORDER, ReportType } | `app/Shell.tsx` | `react`: { useEffect, useRef, useState, ChangeEvent } |
| `features/reports/data.ts` | `lib/firebase.ts`: { db }<br>`lib/types.ts`: { Profile }<br>`features/checklist/data.ts`: { addCheck }<br>`features/checklist/shift.ts`: { shiftKey }<br>`features/checklist/types.ts`: { ChecklistItem }<br>`features/reports/outbox.ts`: { enqueue, flushOutbox, isQueued }<br>`features/reports/photos.ts`: { DraftPhoto }<br>`features/reports/types.ts`: { REPORT_TYPES, AlarmMode, Report, ReportPhoto, ReportType } | `features/checklist/ChecklistView.tsx`<br>`features/log/LogView.tsx`<br>`features/reports/ReportView.tsx`<br>`features/reports/outbox.ts` | `react`: { useEffect, useState }<br>`firebase/firestore`: { Bytes, collection, doc, getDoc, onSnapshot, orderBy, query, serverTimestamp, Timestamp, where, writeBatch, } |
| `features/reports/outbox.ts` | `lib/firebase.ts`: { db }<br>`lib/types.ts`: { Profile }<br>`features/checklist/data.ts`: { addCheck }<br>`features/checklist/types.ts`: { ChecklistItem }<br>`features/reports/data.ts`: { photoDoc, photoPath, reportDoc }<br>`features/reports/types.ts`: { AlarmMode, ReportType } | `app/Shell.tsx`<br>`features/auth/session.ts`<br>`features/checklist/ChecklistView.tsx`<br>`features/log/LogView.tsx`<br>`features/reports/ReportView.tsx`<br>`features/reports/data.ts` | `react`: { useSyncExternalStore }<br>`idb-keyval`: { clear, createStore, del, entries, set }<br>`firebase/firestore`: { doc, getDocFromServer, setDoc, writeBatch } |
| `features/reports/photos.ts` | — | `features/reports/ReportView.tsx`<br>`features/reports/data.ts` | — |
| `features/reports/types.ts` | — | `features/checklist/ChecklistView.tsx`<br>`features/checklist/TemplateEditor.tsx`<br>`features/checklist/data.ts`<br>`features/checklist/types.ts`<br>`features/log/LogView.tsx`<br>`features/reports/ReportView.tsx`<br>`features/reports/data.ts`<br>`features/reports/outbox.ts` | — |
| `lib/api.ts` | `lib/firebase.ts`: { AUTH_EMULATOR, db, firebaseConfig, useEmulators }<br>`lib/ids.ts`: { idToEmail, idToPassword }<br>`lib/types.ts`: { AuditAction, Profile, Role } | `features/admin/UserSheets.tsx`<br>`features/auth/Login.tsx` | `firebase/app`: { deleteApp, initializeApp }<br>`firebase/auth`: { connectAuthEmulator, createUserWithEmailAndPassword, inMemoryPersistence, initializeAuth, signInWithEmailAndPassword, }<br>`firebase/firestore`: { collection, deleteField, doc, getDoc, serverTimestamp, writeBatch, WriteBatch } |
| `lib/firebase.ts` | — | `features/admin/UserSheets.tsx`<br>`features/admin/data.ts`<br>`features/auth/Login.tsx`<br>`features/auth/session.ts`<br>`features/checklist/data.ts`<br>`features/map/data.ts`<br>`features/reports/data.ts`<br>`features/reports/outbox.ts`<br>`lib/api.ts` | `firebase/app`: { initializeApp }<br>`firebase/auth`: { connectAuthEmulator, getAuth }<br>`firebase/firestore`: { connectFirestoreEmulator, initializeFirestore, persistentLocalCache, persistentMultipleTabManager } |
| `lib/format.ts` | — | `features/admin/UserSheets.tsx`<br>`features/admin/UsersView.tsx`<br>`features/checklist/ChecklistView.tsx`<br>`features/log/LogView.tsx` | — |
| `lib/ids.ts` | — | `features/admin/UserSheets.tsx`<br>`features/auth/Login.tsx`<br>`lib/api.ts` | — |
| `lib/online.ts` | — | `app/Shell.tsx` | `react`: { useSyncExternalStore } |
| `lib/theme.ts` | — | `app/ThemeToggle.tsx` | `react`: { useEffect, useState } |
| `lib/types.ts` | — | `app/Shell.tsx`<br>`features/admin/RecordsView.tsx`<br>`features/admin/UserSheets.tsx`<br>`features/admin/UsersView.tsx`<br>`features/admin/data.ts`<br>`features/auth/session.ts`<br>`features/checklist/ChecklistView.tsx`<br>`features/checklist/TemplateEditor.tsx`<br>`features/checklist/data.ts`<br>`features/log/LogView.tsx`<br>`features/map/data.ts`<br>`features/reports/ReportView.tsx`<br>`features/reports/data.ts`<br>`features/reports/outbox.ts`<br>`lib/api.ts` | `firebase/firestore`: { Timestamp } |
| `main.tsx` | `app/App.tsx`: { App }<br>`app/pwa.ts` | — | `react`: { StrictMode }<br>`react-dom/client`: { createRoot } |

</div>

### נספח ב: `global.css` כלשונו

```css
/* טוקני העיצוב והרכיבים הועברו כמו שהם מ-prototype.html. */
:root{
  --bg:#E9EDF0; --surface:#FFFFFF; --surface-2:#F4F6F8; --ink:#14202A; --muted:#5A6977; --line:#D2D9DF;
  --signal:#F2B705; --signal-ink:#1E1700; --danger:#D93A3F; --ok:#23915A;
  --shadow:0 6px 24px rgba(10,25,40,.18);
  color-scheme:light;
}
@media (prefers-color-scheme: dark){
  :root:not([data-theme="light"]){
    --bg:#0E171F; --surface:#16222D; --surface-2:#1D2B37; --ink:#E6EDF2; --muted:#91A2B1; --line:#2A3A47;
    --shadow:0 6px 24px rgba(0,0,0,.5); color-scheme:dark;
  }
}
:root[data-theme="dark"]{
  --bg:#0E171F; --surface:#16222D; --surface-2:#1D2B37; --ink:#E6EDF2; --muted:#91A2B1; --line:#2A3A47;
  --shadow:0 6px 24px rgba(0,0,0,.5); color-scheme:dark;
}
:root{box-sizing:border-box;padding-top:env(safe-area-inset-top,0px);padding-bottom:env(safe-area-inset-bottom,0px);}
*,*::before,*::after{box-sizing:inherit}
[hidden]{display:none !important}
html{scroll-padding-top:env(safe-area-inset-top,0px);height:100%}
body{margin:0;height:100%;background:var(--bg);color:var(--ink);font-family:"Rubik","Segoe UI","Arial Hebrew",Arial,sans-serif;font-size:16px;line-height:1.5;-webkit-tap-highlight-color:transparent}
#root{height:100%}
button,input,textarea,select{font:inherit;color:inherit}
button{cursor:pointer}
:focus-visible{outline:3px solid var(--signal);outline-offset:2px}
img{max-width:100%}

#app{height:100%;display:grid;grid-template-rows:auto 1fr auto;max-width:720px;margin:0 auto;background:var(--bg)}
header.top{display:flex;align-items:center;gap:12px;padding:12px 16px;background:var(--surface);border-bottom:1px solid var(--line)}
.brand{display:flex;align-items:center;gap:10px;flex:1;min-width:0}
.brand-mark{width:34px;height:34px;border-radius:8px;background:repeating-linear-gradient(-45deg,var(--signal) 0 7px,#1E1700 7px 14px);flex:none}
.brand h1{font-size:17px;font-weight:700;margin:0;line-height:1.2}
.brand small{display:block;color:var(--muted);font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.ghost{background:none;border:1px solid var(--line);border-radius:8px;padding:6px 12px;font-size:14px}

main{position:relative;overflow:hidden;min-height:0}
.view{position:absolute;inset:0;display:none}
.view.active{display:block}
.scroll{overflow-y:auto;height:100%;padding:16px 16px 32px}

nav.tabs{display:grid;grid-template-columns:repeat(var(--n,3),1fr);background:var(--surface);border-top:1px solid var(--line)}
nav.tabs button{background:none;border:0;padding:10px 4px 12px;display:flex;flex-direction:column;align-items:center;gap:3px;font-size:13px;color:var(--muted);position:relative}
nav.tabs button svg{width:22px;height:22px}
nav.tabs button[aria-selected="true"]{color:var(--ink);font-weight:500}
nav.tabs button[aria-selected="true"]::before{content:"";position:absolute;top:0;left:28%;right:28%;height:3px;border-radius:0 0 3px 3px;background:var(--signal)}

/* map */
#map{position:absolute;inset:0;background:#2b3238;direction:ltr}
.leaflet-container{font-family:inherit}
.map-bar{position:absolute;top:10px;left:10px;right:10px;z-index:500;display:flex;flex-direction:column;gap:8px;pointer-events:none}
.map-bar > *{pointer-events:auto}
.area-head{display:flex;align-items:center;gap:8px;background:var(--surface);border-radius:12px;padding:6px 6px 6px 12px;box-shadow:var(--shadow)}
.area-head .back{border:0;background:var(--surface-2);border-radius:9px;padding:8px 12px;display:flex;align-items:center;gap:6px;font-size:14px}
.area-head h2{margin:0;font-size:17px;font-weight:700;flex:1}
.chips{display:flex;gap:8px;overflow-x:auto;padding:2px;scrollbar-width:none}
.chips::-webkit-scrollbar{display:none}
.chip{flex:none;border:1px solid var(--line);background:var(--surface);border-radius:999px;padding:7px 14px;font-size:14px;display:flex;align-items:center;gap:7px;box-shadow:0 2px 8px rgba(0,0,0,.12)}
.chip .dot{width:10px;height:10px;border-radius:50%;background:var(--c,var(--muted))}
.chip[aria-pressed="true"]{background:var(--ink);color:var(--surface);border-color:var(--ink)}
.chip[aria-pressed="true"] .dot{box-shadow:0 0 0 2px var(--surface)}
.chip .count{font-size:12px;opacity:.7}
.hint{align-self:center;background:rgba(20,32,42,.82);color:#fff;border-radius:999px;padding:6px 14px;font-size:14px}

.pin{width:30px;height:30px;border-radius:50%;background:var(--c);border:2px solid #fff;display:grid;place-items:center;box-shadow:0 2px 6px rgba(0,0,0,.45)}
.pin svg{width:16px;height:16px}
.pin.sel{outline:3px solid var(--signal);outline-offset:2px}

/* sheet */
.backdrop{position:fixed;inset:0;background:rgba(5,12,18,.45);z-index:1000;display:none}
.backdrop.open{display:block}
.sheet{position:fixed;left:0;right:0;bottom:0;margin:0 auto;max-width:720px;max-height:82%;overflow-y:auto;background:var(--surface);border-radius:18px 18px 0 0;z-index:1001;padding:8px 20px calc(24px + env(safe-area-inset-bottom,0px));transform:translateY(105%);transition:transform .22s ease}
.sheet.open{transform:none}
@media (prefers-reduced-motion:reduce){.sheet{transition:none}}
.grab{width:40px;height:4px;border-radius:2px;background:var(--line);margin:4px auto 14px}
.card-head{display:flex;gap:12px;align-items:center;margin-bottom:12px}
.card-head .pin{flex:none;width:40px;height:40px}
.card-head .pin svg{width:20px;height:20px}
.card-head h3{margin:0;font-size:20px;line-height:1.25}
.card-head p{margin:0;color:var(--muted);font-size:14px}
.demo-note{background:color-mix(in srgb,var(--signal) 18%,var(--surface));border-inline-start:4px solid var(--signal);border-radius:8px;padding:8px 12px;font-size:14px;margin:0 0 14px}
dl.facts{margin:0;display:grid;grid-template-columns:auto 1fr;gap:8px 16px}
dl.facts dt{color:var(--muted);font-size:14px}
dl.facts dd{margin:0;font-weight:500}
.desc{margin:0 0 14px}

/* forms */
.section-title{font-size:20px;font-weight:700;margin:4px 0 4px}
.lead{color:var(--muted);margin:0 0 18px;font-size:15px}
.field{margin-bottom:18px}
.field > label,.field > .label{display:block;font-weight:500;margin-bottom:8px}
.types{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.type-btn{border:1.5px solid var(--line);background:var(--surface);border-radius:12px;padding:12px;text-align:start;display:flex;gap:10px;align-items:center;font-weight:500}
.type-btn .pin{width:30px;height:30px;flex:none;border-width:0}
.type-btn[aria-pressed="true"]{border-color:var(--ink);box-shadow:inset 0 0 0 1.5px var(--ink)}
textarea{width:100%;min-height:96px;border:1px solid var(--line);border-radius:12px;background:var(--surface);padding:12px;resize:vertical}
input[type=text],input[type=password]{width:100%;border:1px solid var(--line);border-radius:12px;background:var(--surface);padding:12px}
.photos{display:grid;grid-template-columns:repeat(auto-fill,minmax(86px,1fr));gap:8px}
.photo{position:relative;aspect-ratio:1;border-radius:10px;overflow:hidden;background:var(--surface-2)}
.photo img{width:100%;height:100%;object-fit:cover;display:block}
.photo button{position:absolute;top:4px;left:4px;width:26px;height:26px;border-radius:50%;border:0;background:rgba(0,0,0,.65);color:#fff;font-size:16px;line-height:1}
.add-photo{aspect-ratio:1;border:2px dashed var(--line);border-radius:10px;background:none;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;color:var(--muted);font-size:13px}
.add-photo svg{width:26px;height:26px}
.check{display:flex;align-items:center;gap:12px;padding:14px;border:1px solid var(--line);border-radius:12px;background:var(--surface);font-weight:500}
.check input{width:22px;height:22px;accent-color:var(--ink)}
.primary{width:100%;border:0;border-radius:12px;padding:15px;font-weight:700;font-size:17px;background:var(--signal);color:var(--signal-ink)}
.primary:disabled{opacity:.45;cursor:not-allowed}
.err{color:var(--danger);font-size:14px;margin:-8px 0 14px;min-height:1em}

/* log */
.filters{margin:0 -16px 14px;padding:0 16px}
.filters .chip{box-shadow:none}
.day{font-size:14px;color:var(--muted);font-weight:500;margin:18px 0 8px}
.entry{width:100%;display:flex;gap:12px;align-items:flex-start;text-align:start;background:var(--surface);border:1px solid var(--line);border-radius:12px;padding:12px;margin-bottom:8px}
.entry .pin{width:34px;height:34px;flex:none;border-width:0}
.entry-main{flex:1;min-width:0}
.entry-top{display:flex;justify-content:space-between;gap:8px}
.entry-top b{font-weight:500}
.entry-top time{color:var(--muted);font-size:14px;font-variant-numeric:tabular-nums}
.entry p{margin:2px 0 0;color:var(--muted);font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tags{display:flex;gap:6px;flex-wrap:wrap;margin-top:6px}
.tag{font-size:12px;border-radius:6px;padding:2px 8px;background:var(--surface-2);color:var(--muted)}
.tag.ok{background:color-mix(in srgb,var(--ok) 18%,var(--surface));color:var(--ok)}
.empty{text-align:center;color:var(--muted);padding:40px 16px}
.big-photo{position:fixed;inset:0;background:rgba(0,0,0,.92);z-index:1100;display:none;align-items:center;justify-content:center;padding:16px}
.big-photo.open{display:flex}
.big-photo img{max-height:100%;border-radius:8px}

/* login */
#login{height:100%;display:flex;align-items:center;justify-content:center;padding:24px}
.login-box{width:100%;max-width:380px}
.login-box .brand-mark{width:56px;height:56px;border-radius:12px;margin-bottom:18px}
.login-box h1{font-size:26px;margin:0 0 6px;line-height:1.2}
.roles{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.toast{position:fixed;bottom:calc(84px + env(safe-area-inset-bottom,0px));left:50%;transform:translateX(-50%);background:var(--ink);color:var(--surface);padding:10px 18px;border-radius:999px;z-index:1200;font-weight:500;display:none}
.toast.show{display:block}

/* ---- תוספות מעבר לאב-טיפוס, באותו סגנון ---- */
.digits{direction:ltr;text-align:right;letter-spacing:.12em;font-variant-numeric:tabular-nums}
.splash{height:100%;display:grid;place-items:center}
.splash .brand-mark{width:56px;height:56px;border-radius:12px}
.head-row{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:4px}
.head-row .section-title{margin:0}
.actions{display:grid;gap:8px;margin-top:20px}
.secondary{width:100%;border:1px solid var(--line);border-radius:12px;padding:13px;font-weight:500;background:var(--surface)}
.secondary:disabled{opacity:.45;cursor:not-allowed}
.secondary.danger{color:var(--danger)}
.avatar{width:34px;height:34px;border-radius:50%;background:var(--surface-2);border:1px solid var(--line);display:grid;place-items:center;font-weight:700;font-size:14px;flex:none}
.card-head .avatar{width:40px;height:40px;font-size:16px}
.tag.off{background:color-mix(in srgb,var(--danger) 15%,var(--surface));color:var(--danger)}
.audit{list-style:none;margin:0;padding:0}
.audit li{display:flex;justify-content:space-between;gap:12px;padding:10px 0;border-bottom:1px solid var(--line);font-size:14px}
.audit time{color:var(--muted);white-space:nowrap;font-variant-numeric:tabular-nums}
.edit-item{border:1px solid var(--line);border-radius:12px;padding:12px;margin-bottom:10px;background:var(--surface-2);display:grid;gap:10px}
.edit-item .chips{flex-wrap:wrap}
.edit-item .chip{box-shadow:none}
.edit-row{display:flex;gap:8px;align-items:center}
.edit-row input[type=text]{flex:1;min-width:0}
.edit-row input.edit-time{flex:none;width:84px;text-align:center}
.edit-actions{justify-content:flex-end}
.ghost:disabled,.chip:disabled{opacity:.4;cursor:not-allowed}
.danger-text{color:var(--danger)}
.steps{margin:0 0 18px;padding-inline-start:22px;display:grid;gap:8px}
dl.facts a{color:inherit;text-decoration:underline;text-underline-offset:3px}
/* לוח שבועי ביומן המשמרת – באותו סגנון של .chip / .type-btn */
.week-nav{display:flex;align-items:center;justify-content:space-between;gap:8px;margin:0 0 10px;font-weight:500}
.week{display:grid;grid-template-columns:repeat(7,1fr);gap:6px;margin-bottom:6px}
.week button{border:1px solid var(--line);background:var(--surface);border-radius:12px;padding:8px 0 6px;display:flex;flex-direction:column;align-items:center;gap:1px;min-width:0}
.week button small{font-size:12px;color:var(--muted)}
.week button b{font-size:14px;font-weight:500;font-variant-numeric:tabular-nums}
.week-count{font-size:12px;min-height:18px;color:var(--muted);font-variant-numeric:tabular-nums}
.week button.tonight{border-color:var(--signal)}
.week button[aria-pressed="true"]{background:var(--ink);border-color:var(--ink);color:var(--surface)}
.week button[aria-pressed="true"] small,.week button[aria-pressed="true"] .week-count{color:var(--surface);opacity:.8}
.week button:disabled{opacity:.35;cursor:not-allowed}
.icon-btn{padding:5px 8px;display:grid;place-items:center}
.icon-btn svg{width:20px;height:20px;display:block}
/* דף המפה: הסרגל (מערך + שכבות) מעל המפה ולא עליה. אותם .chip ו-.back מהאב-טיפוס. */
.map-page{height:100%;display:flex;flex-direction:column}
.map-panel{background:var(--surface);border-bottom:1px solid var(--line);padding:10px 12px;display:grid;gap:8px;position:relative;z-index:2}
.map-panel .chips{margin:0 -12px;padding:2px 12px}
.map-panel .chip{box-shadow:none}
.panel-row{display:flex;align-items:center;gap:8px;min-height:38px}
.panel-row h2{margin:0;font-size:17px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.panel-row .back{border:0;background:var(--surface-2);border-radius:9px;padding:8px 12px;display:flex;align-items:center;gap:6px;font-size:14px;flex:none}
.area-switch{flex:1;min-width:0;border:0;background:none;padding:4px 2px;display:flex;align-items:center;gap:6px;text-align:start}
.area-switch svg{flex:none;width:16px;height:16px;color:var(--muted)}
.panel-row .ghost{flex:none}
.panel-hint{margin:0;color:var(--muted);font-size:14px}
.map-area{position:relative;flex:1;min-height:0}
.map-fit{display:grid !important;place-items:center}
.map-fit svg{width:16px;height:16px}
.entry[aria-current="true"]{border-color:var(--ink);box-shadow:inset 0 0 0 1.5px var(--ink)}

/* סוג הדריכה אחרי "אזעקה נדרכה" – אפשרויות בסגנון .check */
.check-group{display:grid;gap:6px;margin-top:8px;padding-inline-start:16px}

/* תתי-שכבה במפה, וסימון של עיגול עם צבע אחר בפנים (ארונות אדומים) */
.map-panel .chips.subs{margin-top:6px}
.chips.subs .chip{padding:5px 12px;font-size:13px}
.pin.ring{background:var(--fill);box-shadow:inset 0 0 0 5px var(--c),0 2px 6px rgba(0,0,0,.45)}
.card-head .pin.ring{box-shadow:inset 0 0 0 7px var(--c)}
.entry .pin.ring{border-width:2px;box-shadow:inset 0 0 0 6px var(--c)}
.chip .dot.ring,.chip[aria-pressed="true"] .dot.ring{background:var(--fill);box-shadow:inset 0 0 0 2.5px var(--c),0 0 0 1px var(--surface)}

/* לשונית השכבות של הקב"ט ומיקום נקודה במפה */
.chips.wrap{flex-wrap:wrap;overflow:visible}
.chips.wrap .chip{box-shadow:none}
.records-layer{margin-top:22px;padding-top:14px;border-top:1px solid var(--line)}
.records-title{margin:0;font-size:17px;font-weight:700;display:flex;align-items:center;gap:10px}
.records-title .pin{width:30px;height:30px;flex:none;border-width:0}
.detail-row{display:grid;grid-template-columns:1fr 1.4fr auto;gap:8px;align-items:center}
.detail-row input{min-width:0}
.place-page{position:absolute;inset:0;display:flex;flex-direction:column;background:var(--bg)}
.place-map{position:absolute;inset:0;background:#2b3238;direction:ltr}
.place-actions{background:var(--surface);border-top:1px solid var(--line);padding:10px 12px}
.place-actions .err{margin:0 0 8px;min-height:0}
.place-buttons{display:grid;grid-template-columns:1fr 1.4fr;gap:8px}
.pin.faint{opacity:.5}
.filter-title{margin:0 0 8px;padding-top:12px;border-top:1px solid var(--line);font-size:14px;font-weight:500;color:var(--muted)}
.chips.wrap + .filter-title{margin-top:12px}
.lead + .filter-title{border-top:0;padding-top:0}
/* קב"ט: שש לשוניות בטלפון – שהתוויות יישארו בשורה אחת */
nav.tabs[style*="--n: 6"] button{font-size:11.5px;white-space:nowrap;padding-inline:2px}
```

### נספח ג: אייקונים כלשונם

`src/components/icons.tsx`:

```tsx
import type { CSSProperties } from 'react';
// האייקונים של האב-טיפוס (prototype.html), כמו שהם.
export const ICONS: Record<string, string> = {
  bell:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><path d="M8 2a4 4 0 0 0-4 4v3l-1.5 2h11L12 9V6a4 4 0 0 0-4-4z"/><path d="M6.5 13a1.5 1.5 0 0 0 3 0"/></svg>',
  flame:'<svg viewBox="0 0 16 16" fill="#fff"><path d="M8 1.5c.5 2.5 3.5 3.8 3.5 7.5a3.5 3.5 0 0 1-7 0c0-2 1.2-3 1.8-4.2.4 1 .9 1.6 1.7 1.9C8.3 5.2 7.8 3.4 8 1.5z"/></svg>',
  ext:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="5" y="6" width="5.5" height="8.5" rx="1.5"/><path d="M7.7 6V3.5h3.8M6 3.5h3"/></svg>',
  gate:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"><path d="M2.5 14V3M13.5 14V3M2.5 5h11M2.5 9h11M6 5v9M10 5v9"/></svg>',
  exit:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M10 2.5h3.5v11H10M2.5 8h7.5M7 5l3 3-3 3"/></svg>',
  bolt:'<svg viewBox="0 0 16 16" fill="#fff"><path d="M9.5 1L3.5 9H8l-1 6 6-8.5H8.5z"/></svg>',
  cam:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="1.5" y="5" width="9" height="6.5" rx="1"/><path d="M10.5 7.5l4-2.2v6.4l-4-2.2"/></svg>',
  lock:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="7" width="10" height="7" rx="1.5"/><path d="M5.5 7V5a2.5 2.5 0 0 1 5 0v2"/></svg>',
  unlock:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="7" width="10" height="7" rx="1.5"/><path d="M5.5 7V5a2.5 2.5 0 0 1 4.9-.6"/></svg>',
  walk:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="2.8" r="1.3"/><path d="M6 14l2-4.5 2 2V14M8 9.5l.8-3.8L11.5 8M8.8 5.7L6 7v2"/></svg>',
  alert:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M8 2L1.5 13.5h13z"/><path d="M8 6.5v3.2M8 11.6v.1"/></svg>',
  // תוספות לצ'ק ליסט, באותו סגנון
  check:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 8.5l3 3 6-7"/></svg>',
  wrench:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10.5 2a3.2 3.2 0 0 0-3 4.3L2.5 11.3a1.4 1.4 0 0 0 2 2l5-5A3.2 3.2 0 0 0 14 5.5l-2 2-2-.5-.5-2 2-2a3.2 3.2 0 0 0-1-.9z"/></svg>',
  cart:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M2 3h2l1.5 7.5h7L14 5H4.5"/><circle cx="6" cy="13" r="1"/><circle cx="12" cy="13" r="1"/></svg>',
  cannon:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M3 14h6M6 14V9M4 10.5l7-5 1.5 2-7 5zM14 3v.1M12.5 1.8v.1M14.6 5.2v.1"/></svg>',
  magnet:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 2.5v6a4.5 4.5 0 0 0 9 0v-6h-3v6a1.5 1.5 0 0 1-3 0v-6zM3.5 5.5h3M9.5 5.5h3"/></svg>',
  laser:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 8h6" stroke-dasharray="1.5 2"/><rect x="1.5" y="5.5" width="3" height="5" rx=".8"/><rect x="11.5" y="5.5" width="3" height="5" rx=".8"/></svg>',
  task:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="2.5" width="10" height="11.5" rx="1.5"/><path d="M5.5 6h5M5.5 9h5M5.5 12h3" stroke-linecap="round"/></svg>'
};

/** סיכה צבעונית עם אייקון. מחרוזת HTML, כי Leaflet צריך כך את הסמנים. */
export function pinHTML(color: string, icon: string, extra = '', fill?: string): string {
  if (fill) return `<span class="pin ring ${extra}" style="--c:${color};--fill:${fill}"></span>`;
  return `<span class="pin ${extra}" style="--c:${color}">${ICONS[icon] ?? ''}</span>`;
}

/** אותה סיכה כקומפוננטה, לכרטיסים ולרשימות. */
export function Pin({ color, icon, fill }: { color: string; icon: string; fill?: string }) {
  if (fill) return <span className="pin ring" style={{ '--c': color, '--fill': fill } as CSSProperties} />;
  return <span className="pin" style={{ '--c': color } as CSSProperties} dangerouslySetInnerHTML={{ __html: ICONS[icon] ?? '' }} />;
}
```

לשוניות (`src/app/Shell.tsx`):

```tsx
const TABS: { id: TabId; label: string; icon: ReactNode; officerOnly?: boolean }[] = [
  { id: 'map', label: 'מפה', icon: <svg {...ICON_PROPS}><path d="M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2z" /><path d="M9 4v14M15 6v14" /></svg> },
  { id: 'report', label: 'דיווח', icon: <svg {...ICON_PROPS}><rect x="4" y="3" width="16" height="18" rx="2" /><path d="M12 8v8M8 12h8" /></svg> },
  { id: 'log', label: 'יומן משמרת', icon: <svg {...ICON_PROPS}><path d="M8 6h12M8 12h12M8 18h12" /><circle cx="4" cy="6" r="1" /><circle cx="4" cy="12" r="1" /><circle cx="4" cy="18" r="1" /></svg> },
  { id: 'checklist', label: "צ'ק ליסט", icon: <svg {...ICON_PROPS}><rect x="5" y="4" width="14" height="17" rx="2" /><path d="M9 4V3h6v1M9 12.5l2 2 4-4" /></svg> },
  { id: 'records', label: 'שכבות', officerOnly: true, icon: <svg {...ICON_PROPS}><path d="M12 3l9 5-9 5-9-5z" /><path d="M3 13l9 5 9-5" /></svg> },
  { id: 'users', label: 'שומרים', officerOnly: true, icon: <svg {...ICON_PROPS}><circle cx="9" cy="8" r="3.5" /><path d="M2.5 20c.5-3.5 3.2-5.5 6.5-5.5s6 2 6.5 5.5M16 4.6a3.5 3.5 0 0 1 0 6.8M18 14.8c2 .7 3.2 2.5 3.5 5.2" /></svg> },
];
```

מצב תצוגה (`src/app/ThemeToggle.tsx`):

```tsx
{toLight ? (
        <svg {...ICON}><circle cx="12" cy="12" r="4" /><path d="M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4L6 18M18 6l1.4-1.4" /></svg>
      ) : (
        <svg {...ICON}><path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z" /></svg>
      )}
```

מפה (`src/features/map/MapView.tsx`):

```tsx
const CHEVRON_BACK = <svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M6 3l5 5-5 5" /></svg>;
const CHEVRON_DOWN = <svg viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 6l4 4 4-4" /></svg>;
const FIT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';
```

מצלמה ב"הוספת תמונה" (`src/features/reports/ReportView.tsx`):

```tsx
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round"><path d="M4 8h3l2-3h6l2 3h3v11H4z" /><circle cx="12" cy="13" r="3.5" /></svg>
```

אייקון האפליקציה (`public/icon.svg`):

```svg
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <defs>
    <pattern id="s" width="14" height="14" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
      <rect width="7" height="14" fill="#F2B705"/>
      <rect x="7" width="7" height="14" fill="#1E1700"/>
    </pattern>
    <clipPath id="c"><rect width="64" height="64" rx="14"/></clipPath>
  </defs>
  <rect width="64" height="64" fill="url(#s)" clip-path="url(#c)"/>
</svg>
```

### נספח ד: `firestore.rules` כלשונו

```
rules_version = '2';

// ניהול משתמשים (users, userPrivate, audit): רק קב"ט פעיל כותב, מהאפליקציה (src/lib/api.ts). אין Cloud Functions.
service cloud.firestore {
  match /databases/{database}/documents {

    function signedIn() {
      return request.auth != null;
    }
    function me() {
      return get(/databases/$(database)/documents/users/$(request.auth.uid)).data;
    }
    function isActive() {
      return signedIn()
        && exists(/databases/$(database)/documents/users/$(request.auth.uid))
        && me().active == true;
    }
    // לשימוש בכל אוספי הנתונים (מפה, דיווחים, צ'ק ליסט).
    function canUseApp() {
      return isActive();
    }
    function isOfficer() {
      return canUseApp() && me().role == 'officer';
    }

    match /users/{uid} {
      // כל משתמש קורא את המסמך של עצמו גם כשהוא לא פעיל, כדי שהאפליקציה תדע לנתק אותו.
      allow read: if (signedIn() && request.auth.uid == uid) || isOfficer();
      // רישום: נכתב יחד עם userPrivate (הת.ז) באותה פעולה.
      allow create: if isOfficer()
        && request.resource.data.keys().hasOnly(['name', 'role', 'active', 'createdAt', 'createdBy'])
        && validProfile(request.resource.data)
        && request.resource.data.active == true
        && request.resource.data.createdAt == request.time
        && request.resource.data.createdBy == request.auth.uid
        && existsAfter(/databases/$(database)/documents/userPrivate/$(uid));
      // עריכה והשבתה. את התפקיד וההשבתה של עצמו הקב"ט לא משנה.
      allow update: if isOfficer()
        && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['name', 'role', 'active'])
        && validProfile(request.resource.data)
        && request.resource.data.active is bool
        && (uid != request.auth.uid
          || (request.resource.data.role == resource.data.role && request.resource.data.active == resource.data.active));
    }

    function validProfile(u) {
      return u.name is string && u.name.size() >= 2 && u.name.size() <= 60
        && u.role in ['guard', 'officer'];
    }

    // ת.ז וטלפון – רק הקב"ט. הת.ז לא משתנה אחרי הרישום.
    match /userPrivate/{uid} {
      allow read: if isOfficer();
      allow create: if isOfficer()
        && request.resource.data.keys().hasOnly(['idNumber', 'phone'])
        && request.resource.data.idNumber is string && request.resource.data.idNumber.matches('^[0-9]{9}$')
        && validPhone(request.resource.data);
      allow update: if isOfficer()
        && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['phone'])
        && validPhone(request.resource.data);
    }

    function validPhone(p) {
      return !('phone' in p) || (p.phone is string && p.phone.matches('^05[0-9]{8}$'));
    }

    // יומן פעולות הניהול: נכתב יחד עם כל פעולה, בשם הקב"ט שביצע אותה. אין עריכה או מחיקה.
    match /audit/{entryId} {
      allow read: if isOfficer();
      allow create: if isOfficer()
        && request.resource.data.keys().hasOnly(['action', 'actorUid', 'actorName', 'targetUid', 'targetName', 'at'])
        && request.resource.data.action in ['user.create', 'user.update', 'user.deactivate', 'user.activate']
        && request.resource.data.actorUid == request.auth.uid
        && request.resource.data.actorName == me().name
        && request.resource.data.targetUid is string
        && request.resource.data.targetName is string
        && request.resource.data.at == request.time;
    }

    // מפה: כל משתמש פעיל קורא. נקודות – הקב"ט כותב מלשונית השכבות. כל השאר רק דרך scripts/seed-map.mjs.
    match /maps/{id} {
      allow read: if canUseApp();
    }
    // תמונות המפה (התוכנית החינמית לא כוללת Storage).
    match /mapImages/{id} {
      allow read: if canUseApp();
    }
    match /areas/{id} {
      allow read: if canUseApp();
    }
    match /layers/{id} {
      allow read: if canUseApp();
    }
    match /points/{id} {
      allow read: if canUseApp();
      allow create, update: if isOfficer() && validPoint(request.resource.data);
      allow delete: if isOfficer();
    }

    function validPoint(p) {
      return p.keys().hasOnly(['areaId', 'layerId', 'subId', 'x', 'y', 'name', 'desc', 'details', 'updatedBy', 'updatedAt'])
        && exists(/databases/$(database)/documents/areas/$(p.areaId))
        && exists(/databases/$(database)/documents/layers/$(p.layerId))
        && (!('subId' in p) || p.subId is string)
        && p.x is number && p.x >= 0 && p.x <= 10000
        && p.y is number && p.y >= 0 && p.y <= 10000
        && p.name is string && p.name.matches('(?s).*\\S.*') && p.name.size() <= 100
        && p.desc is string && p.desc.size() <= 1000
        && p.details is list && p.details.size() <= 30
        && p.updatedBy == request.auth.uid
        && p.updatedAt == request.time;
    }

    // דיווחים: יומן משותף – כל משתמש פעיל רואה את כל הדיווחים. כל שומר כותב רק בשמו. אין עריכה או מחיקה.
    match /reports/{id} {
      allow read: if canUseApp();
      allow create: if canUseApp() && validReport(request.resource.data);
    }

    // תמונות דיווחים (מסמך לכל תמונה, reportId-n): כולם רואים (יומן משותף); השומר כותב רק לדיווח שלו.
    // כתיבה חוזרת (שליחה שנקטעה באמצע) מותרת רק כל עוד הדיווח עצמו לא נשלח. אחרי זה התמונה נעולה. אין מחיקה.
    match /reportPhotos/{id} {
      allow read: if canUseApp();
      allow create: if validPhoto(id, request.resource.data);
      allow update: if validPhoto(id, request.resource.data) && resource.data.guardUid == request.auth.uid;
    }

    function validPhoto(id, p) {
      return canUseApp()
        && p.keys().hasOnly(['reportId', 'guardUid', 'data'])
        && p.guardUid == request.auth.uid
        && p.reportId is string && p.reportId.matches('^[A-Za-z0-9]{20}$')
        && id.matches('^' + p.reportId + '-[0-9]{1,2}$')
        && p.data is bytes && p.data.size() < 1000000
        && !exists(/databases/$(database)/documents/reports/$(p.reportId));
    }

    function validShift(s) {
      return s is string && s.matches('^[0-9]{4}-[0-9]{2}-[0-9]{2}$');
    }

    // צ'ק ליסט: רשימת המשימות – כולם קוראים, הקב"ט עורך.
    match /checklist/{id} {
      allow read: if canUseApp();
      allow write: if isOfficer()
        && request.resource.data.keys().hasOnly(['items', 'updatedBy', 'updatedAt'])
        && request.resource.data.items is list
        && request.resource.data.items.size() <= 50
        && request.resource.data.updatedBy == request.auth.uid
        && request.resource.data.updatedAt == request.time;
    }

    // סימוני "בוצע": כל השומרים במשמרת רואים אותם (כדי לא לעשות פעמיים). אי אפשר לערוך או למחוק.
    match /checks/{id} {
      allow read: if canUseApp();
      allow create: if canUseApp() && validCheck(request.resource.data);
    }

    function validCheck(c) {
      return c.keys().hasOnly(['shift', 'itemId', 'title', 'guardUid', 'guardName', 'clientTime', 'at', 'reportId'])
        && validShift(c.shift)
        && c.itemId is string && c.itemId.size() <= 60
        && c.title is string && c.title.size() <= 200
        && c.guardUid == request.auth.uid
        && c.guardName == me().name
        && c.at == request.time
        && c.clientTime is timestamp
        && c.clientTime < request.time + duration.value(5, 'm')
        // סימון דרך דיווח – הדיווח נכתב באותה פעולה, על ידי אותו שומר.
        && (!('reportId' in c)
          || getAfter(/databases/$(database)/documents/reports/$(c.reportId)).data.guardUid == request.auth.uid);
    }

    // הכללים של הטופס (כמו validateDraft באפליקציה).
    function validReport(r) {
      return r.keys().hasOnly(['type', 'guardUid', 'guardName', 'note', 'alarm', 'alarmMode', 'photos', 'shift', 'clientTime', 'createdAt'])
        && validShift(r.shift)
        && r.guardUid == request.auth.uid
        && r.guardName == me().name
        && r.createdAt == request.time
        && r.clientTime is timestamp
        && r.clientTime < request.time + duration.value(5, 'm')
        && r.note is string && r.note.size() <= 2000
        && r.photos is list && r.photos.size() <= 20
        && (
          (r.type == 'close' && r.photos.size() >= 1 && r.alarm is bool
            && (r.alarm ? r.get('alarmMode', null) in ['full', 'house2', 'house1'] : r.get('alarmMode', null) == null))
          || (r.type == 'open' && r.photos.size() >= 1 && r.alarm is bool && r.get('alarmMode', null) == null)
          || (r.type == 'patrol' && r.photos.size() == 0 && r.alarm == null && r.get('alarmMode', null) == null)
          || (r.type in ['incident', 'problem'] && r.note.matches('(?s).*\\S.*') && r.alarm == null && r.get('alarmMode', null) == null)
        );
    }

    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

<div dir="rtl">

</div>
