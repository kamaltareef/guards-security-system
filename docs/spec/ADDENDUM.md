<div dir="rtl">

# השלמות למפרט ההסבה ל-Flutter

משלים את `FLUTTER_MIGRATION.md`. התשובות נכתבו מתוך הקוד של מערכת ה-Web, שהועתק כלשונו ל-`web-src/` (ראו סעיף "על העותק" בסוף).
כל הפניה היא `קובץ:שורה` בתוך `web-src/`. מה שמסומן **(מקריאת קוד)** לא הורץ ולא נבדק במכשיר.

גרסת Leaflet: **1.9.4**. ברירות המחדל של Leaflet שמוזכרות כאן נבדקו מול `node_modules/leaflet` של הפרויקט.

---

## חלק א: מפה

### 1. אילו שכבות נבחרות (`selLayers`) כשנכנסים לאתר, וכשעוברים למערך?

- **בכניסה:** אף שכבה. `selLayers` מתחיל כקבוצה ריקה. לכן כשנכנסים למערך בפעם הראשונה המפה מציגה רק את הפוליגון, והסרגל אומר "בחרו שכבה כדי להציג אותה על המפה".
- **במעבר למערך:** `selLayers` **לא משתנה**. `openArea` רק סוגר את החלונית ומחליף `areaId`. השכבות שנבחרו במערך הקודם ממשיכות להיות בחורות, גם אם אין להן נקודות במערך החדש (הן פשוט לא מוצגות, כי הבורר מראה רק את `present`). גם `hiddenSubs` נשמר.
- **בחזרה ל"כל האתר":** אותו דבר. הבחירה נשמרת בזיכרון, ולא מוצגת (אין בורר שכבות במסך האתר).

`web-src/src/features/map/MapView.tsx:63-65`
```tsx
const [areaId, setAreaId] = useState<string | null>(null);
const [selLayers, setSelLayers] = useState<Set<string>>(() => new Set());
const [hiddenSubs, setHiddenSubs] = useState<Set<string>>(() => new Set());
```
`web-src/src/features/map/MapView.tsx:86-89`
```tsx
const openArea = (id: string | null) => {
  setSheetOpen(false);
  setAreaId(id);
};
```
`web-src/src/features/map/MapView.tsx:72` – רק שכבות שיש להן נקודות במערך מוצגות בבורר:
```tsx
const present = layers.filter((l) => areaPoints.some((p) => p.layerId === l.id));
```

### 2. הצ'יפ "הכול": מתי הוא מסומן, ומה קורה בלחיצה?

- **מסומן (`aria-pressed=true`)** כשיש לפחות שכבה אחת במערך, וכל השכבות שיש בהן נקודות במערך (`present`) בחורות. שכבות בחורות שאין להן נקודות במערך לא משפיעות.
- **בלחיצה:**
  - סוגר את החלונית.
  - אם הוא מסומן: מוריד מ-`selLayers` את כל שכבות `present`. אחרת: מוסיף את כולן. שכבות שאינן ב-`present` (נבחרו במערך אחר) **נשארות כמו שהן**.
  - **מאפס את `hiddenSubs` לגמרי**, של כל השכבות, בשני המקרים.
- הצ'יפ מוצג רק כשיש `present` (בתוך `present.length > 0`).

`web-src/src/features/map/MapView.tsx:73`
```tsx
const allOn = present.length > 0 && present.every((l) => selLayers.has(l.id));
```
`web-src/src/features/map/MapView.tsx:104-112`
```tsx
const toggleAll = () => {
  setSheetOpen(false);
  setSelLayers((s) => {
    const next = new Set(s);
    present.forEach((l) => (allOn ? next.delete(l.id) : next.add(l.id)));
    return next;
  });
  setHiddenSubs(new Set());
};
```
`web-src/src/features/map/MapView.tsx:341`
```tsx
<button className="chip" aria-pressed={allOn} onClick={toggleAll}>הכול</button>
```

### 3. לחיצה על צ'יפ של שכבה: מה קורה ל-`selLayers` ול-`hiddenSubs`?

- **`selLayers`:** החלפה (toggle) של השכבה הזו בלבד.
- **`hiddenSubs`:** בשני הכיוונים (בחירה וגם ביטול) נמחקת ההסתרה של כל תתי-השכבה של **השכבה הזו** (`showWhole`). הסתרות של שכבות אחרות נשארות. כלומר: שכבה שנבחרת שוב מופיעה תמיד שלמה.
- החלונית נסגרת.
- **תתי-שכבה (`toggleSubs`):** אם אף אחת מהקבוצה לא מוסתרת – מסתירים את כל הקבוצה; אחרת – מציגים את כל הקבוצה. `group` מאחד כמה תתי-שכבה לצ'יפ אחד.
- שורת `SubChips` מוצגת לכל שכבה בחורה, רק אם יש לה **2 בחירות ומעלה** עם נקודות במערך.

`web-src/src/features/map/MapView.tsx:90-103`
```tsx
const toggleLayer = (id: string) => {
  setSheetOpen(false);
  setSelLayers((s) => {
    const next = new Set(s);
    if (!next.delete(id)) next.add(id);
    return next;
  });
  // שכבה שנבחרת מחדש מופיעה שלמה.
  setHiddenSubs((h) => showWhole(h, layers.find((l) => l.id === id)));
};
const toggleSubs = (subs: SubLayer[]) => {
  setSheetOpen(false);
  setHiddenSubs((h) => toggleHidden(h, subs));
};
```
`web-src/src/features/map/SubChips.tsx:16-25`
```tsx
export function toggleHidden(hidden: Set<string>, subs: SubLayer[]) {
  const next = new Set(hidden);
  const hide = !subs.some((s) => hidden.has(s.id));
  subs.forEach((s) => (hide ? next.add(s.id) : next.delete(s.id)));
  return next;
}

export const showWhole = (hidden: Set<string>, layer: Layer | undefined) =>
  new Set([...hidden].filter((id) => !layer?.subs?.some((s) => s.id === id)));
```
`web-src/src/features/map/MapView.tsx:75-77` – מה מוצג בפועל:
```tsx
const shown = areaPoints
  .filter((p) => selLayers.has(p.layerId) && !(p.subId && hiddenSubs.has(p.subId)))
  .sort((a, b) => layerOrder(a.layerId) - layerOrder(b.layerId) || a.name.localeCompare(b.name, 'he'));
```

### 4. כל האפשרויות שנמסרות ל-Leaflet

**`L.map`** – זהה ב-`MapView` וב-`PlaceOnMap`:

`web-src/src/features/map/MapView.tsx:139-142` (וגם `web-src/src/features/admin/PlaceOnMap.tsx:58-61`)
```tsx
map = L.map(el, {
  crs: L.CRS.Simple, zoomSnap: 0.25, zoomControl: false, attributionControl: false,
  maxBounds: [[-200, -200], [H + 200, W + 200]], maxBoundsViscosity: 0.8,
});
```

| אפשרות | ערך | מקור |
|---|---|---|
| `crs` | `L.CRS.Simple` | בקוד |
| `zoomSnap` | `0.25` | בקוד |
| `zoomControl` | `false` (נוסף ידנית, ראו 6) | בקוד |
| `attributionControl` | `false` | בקוד |
| `maxBounds` | `[[-200,-200],[H+200,W+200]]` | בקוד |
| `maxBoundsViscosity` | `0.8` | בקוד |
| `minZoom` | **לא נמסר.** ב-`MapView` נקבע בכל התאמה ב-`setMinZoom` (ראו 5). ב-`PlaceOnMap` לא נקבע בכלל, ולכן ברירת המחדל של Leaflet: **0** | `getMinZoom` של Leaflet |
| `maxZoom` | **לא נמסר**, ול-`imageOverlay` אין `maxZoom` → **אין גבול להגדלה** (Infinity) | `getMaxZoom` של Leaflet |
| `zoomDelta` | לא נמסר → `1` (צעד של כפתורי +/−) | ברירת מחדל |
| `wheelPxPerZoomLevel` | לא נמסר → `60` | ברירת מחדל |
| `bounceAtZoomLimits` | לא נמסר → `true` | ברירת מחדל |
| `touchZoom` | לא נמסר → `Browser.touch` (פעיל בטלפון) | ברירת מחדל |
| `tap` | **לא קיים ב-1.9.4** (הוסר ב-1.8). במקומו `tapHold`, שפעיל כברירת מחדל רק ב-Safari בטלפון (לחיצה ארוכה של 600ms ⇒ `contextmenu`). לא בשימוש אצלנו | ברירת מחדל |
| `dragging`, `doubleClickZoom`, `scrollWheelZoom`, `boxZoom`, `inertia` | לא נמסרו → פעילים (ברירות המחדל) | ברירת מחדל |

**`L.control.zoom`** – `web-src/src/features/map/MapView.tsx:143` (וגם `PlaceOnMap.tsx:62`)
```tsx
L.control.zoom({ position: 'bottomleft', zoomInTitle: 'הגדלה', zoomOutTitle: 'הקטנה' }).addTo(map);
```
הטקסטים של הכפתורים הם ברירת המחדל: `+` ו-`−` (U+2212), בתוך `<span aria-hidden="true">`.

**`L.imageOverlay`** – בלי אפשרויות. `web-src/src/features/map/MapView.tsx:162` (וגם `PlaceOnMap.tsx:63`)
```tsx
L.imageOverlay(image, [[0, 0], [H, W]]).addTo(map);
```

**`L.polygon`** – ארבעה סוגים:

| מתי | אפשרויות | שורה |
|---|---|---|
| "כל האתר": כל מערך עם פוליגון, לחיץ → `openArea` | `{ color: '#F2B705', weight: 2, fillColor: '#F2B705', fillOpacity: 0.12 }` | `MapView.tsx:221` |
| מערך עם פוליגון: מסכה (פוליגון עם חור) | `{ stroke: false, fillColor: '#081018', fillOpacity: 0.62, interactive: false }`, החיצוני `[[-2000,-2000],[-2000,W+2000],[H+2000,W+2000],[H+2000,-2000]]` | `MapView.tsx:229-230`, `PlaceOnMap.tsx:66-67` |
| מערך עם פוליגון: מסגרת | `{ color: '#F2B705', weight: 3, fill: false, interactive: false }` | `MapView.tsx:231`, `PlaceOnMap.tsx:68` |
| שטח חיצוני (`poly: null`): קווי המבנים, לחיצים → `openArea` | `{ color: '#ffffff', weight: 1, opacity: 0.5, fillOpacity: 0, dashArray: '4 4' }` | `MapView.tsx:235` |

ב-`PlaceOnMap` בשטח החיצוני **אין** פוליגונים בכלל.

**`L.marker` + `L.divIcon`:**

| איפה | אפשרויות הסמן | `divIcon` |
|---|---|---|
| `MapView`, כל נקודה מוצגת (`MapView.tsx:245-251`) | `keyboard: true`, `title: p.name`; `on('click') → showPoint(p)` | `className: ''`, `html: pinHTML(color, icon, p.id === selectedId ? 'sel' : '', fill)`, `iconSize: [30, 30]`, `iconAnchor: [15, 15]` |
| `PlaceOnMap`, נקודות קיימות (`PlaceOnMap.tsx:81-84`) | `interactive: false` | `html: pinHTML(..., 'faint', ...)`, `iconSize: [30, 30]`, `iconAnchor: [15, 15]` |
| `PlaceOnMap`, הסמן שמזיזים (`PlaceOnMap.tsx:87-92`) | `draggable: true`, `zIndexOffset: 1000`, `title: draft.name` | `html: pinHTML(..., 'sel', ...)`, `iconSize: [30, 30]`, `iconAnchor: [15, 15]` |

`iconAnchor: [15, 15]` = מרכז הסיכה (לא תחתית) יושב על הנקודה.

**המרת קואורדינטות:** `ll = ({x, y}) => [H - y, x]` (`MapView.tsx:55`, `PlaceOnMap.tsx:53`).

### 5. `fitTo`, `focusPoint` ו-`pendingFit`

`web-src/src/features/map/MapView.tsx:40-47`
```tsx
/** מתאים את התצוגה לגבולות, ולא מאפשר להתרחק יותר מדי מהתמונה (כמו fitTo באב-טיפוס). */
function fitTo(map: L.Map, bounds: L.LatLngBoundsExpression, imgBounds: L.LatLngBoundsExpression, pad: L.PointTuple) {
  map.invalidateSize();
  map.setMinZoom(-5);
  map.fitBounds(bounds, { padding: pad });
  const z = map.getBoundsZoom(imgBounds, false);
  map.setMinZoom(Math.min(z, map.getZoom()) - 0.5);
}
```
הסדר חשוב: `setMinZoom(-5)` לפני `fitBounds`, כי `fitBounds` לא יורד מתחת ל-`minZoom` הקודם. אחרי ההתאמה `minZoom` = הקטן מבין "כל התמונה נכנסת" ו"הזום הנוכחי", פחות 0.5.

`web-src/src/features/map/MapView.tsx:117-125`
```tsx
/** מהרשימה: מקרבים אל הנקודה, כך שתישאר גלויה מעל הכרטיס, ופותחים אותו. */
const focusPoint = (p: MapPoint) => {
  const map = mapRef.current;
  if (map && containerHasSize() && !pendingFit.current) {
    map.setView(ll(p), Math.max(map.getZoom(), 1), { animate: false });
    map.panBy([0, map.getSize().y * 0.22], { animate: false });
  }
  showPoint(p);
};
```
`panBy` חיובי ב-y מזיז את התצוגה למטה, כך שהנקודה עולה לחלק העליון של המפה, מעל החלונית.

**`pendingFit`** – דגל "צריך להתאים כשאפשר":

`web-src/src/features/map/MapView.tsx:60-61, 165-166`
```tsx
const pendingFit = useRef(true);
const fitRef = useRef(() => {});
// ... בסוף create():
pendingFit.current = true;
setMapVersion((v) => v + 1);
```
`web-src/src/features/map/MapView.tsx:169-177` – ה-`ResizeObserver`:
```tsx
const ro = new ResizeObserver(() => {
  if (!containerHasSize()) return;
  if (!map) return create();
  map.invalidateSize({ pan: true, animate: false }); // שומר על המרכז כשהסרגל גדל (עוד שורת תתי-שכבה)
  if (pendingFit.current) fitRef.current();
});
ro.observe(el);
if (containerHasSize()) create();
```
`web-src/src/features/map/MapView.tsx:187-210`
```tsx
const fitView = () => {
  const map = mapRef.current;
  if (!map) return;
  if (!active || !containerHasSize()) {
    pendingFit.current = true;
    return;
  }
  pendingFit.current = false;
  const imgBounds: L.LatLngBoundsExpression = [[0, 0], [H, W]];
  if (area?.poly) {
    fitTo(map, L.latLngBounds(area.poly.map(ll)), imgBounds, [24, 24]);
  } else {
    const f = site.focus;
    fitTo(map, [[H - f.y2, f.x1], [H - f.y1, f.x2]], imgBounds, [6, 6]);
  }
};
fitRef.current = fitView;
useEffect(fitView, [areaId, mapVersion]);
useEffect(() => {
  if (!active) return;
  mapRef.current?.invalidateSize();
  if (pendingFit.current) fitView();
}, [active]);
```

**מה קורה:**
- **מעבר בין מערכים:** `areaId` משתנה → `fitView`. מערך עם פוליגון: התאמה לפוליגון עם ריפוד 24. שטח חיצוני (`poly: null`) או "כל האתר": התאמה ל-`site.focus` עם ריפוד 6. הזום והמיקום הקודמים לא נשמרים.
- **בחירה מחדש של אותו מערך** (מ"מעבר למערך"): `areaId` לא משתנה, ולכן **אין התאמה מחדש** – התצוגה נשארת איפה שהמשתמש הזיז אותה.
- **חזרה ללשונית:** ה-`section` עובר מ-`display:none` ל-`block`. `useEffect([active])` קורא `invalidateSize`, ואם משהו ביקש התאמה בזמן שהלשונית הייתה מוסתרת – מתאים. בנוסף ה-`ResizeObserver` רואה שינוי גודל וקורא `invalidateSize({pan:true})`. אם לא היה `pendingFit`, **הזום והמיקום נשמרים** מהפעם הקודמת.
- **שינוי גובה הסרגל** (שורת תתי-שכבה נוספת): `invalidateSize({pan:true})` שומר על המרכז, בלי התאמה מחדש.
- **נתונים שמתעדכנים** (נקודה נוספה, פוליגון השתנה): אין התאמה מחדש.

### 6. כפתור "התאמה למסך" ופקדי הזום

**יצירה:** `web-src/src/features/map/MapView.tsx:143-161`
```tsx
L.control.zoom({ position: 'bottomleft', zoomInTitle: 'הגדלה', zoomOutTitle: 'הקטנה' }).addTo(map);
// כפתור "התאמה למסך" – חזרה לכל המערך אחרי הזזה והגדלה.
const Fit = L.Control.extend({
  onAdd() {
    const bar = L.DomUtil.create('div', 'leaflet-bar');
    const a = L.DomUtil.create('a', 'map-fit', bar);
    a.href = '#';
    a.title = 'התאמה למסך';
    a.setAttribute('role', 'button');
    a.setAttribute('aria-label', 'התאמה למסך');
    a.innerHTML = FIT_ICON;
    L.DomEvent.on(a, 'click', (e) => {
      L.DomEvent.stop(e);
      fitRef.current();
    });
    return bar;
  },
});
new Fit({ position: 'bottomleft' }).addTo(map);
```
- שני הפקדים באותה פינה (`bottomleft`). בפינות התחתונות Leaflet מכניס פקד חדש **לפני** הקודמים (`corner.insertBefore(container, corner.firstChild)`), ולכן "התאמה למסך" מופיע **מעל** כפתורי הזום, כקופסה נפרדת.
- "התאמה למסך" קורא ל-`fitView` הרגיל (כולל דחייה אם המפה לא גלויה).
- ב-`PlaceOnMap` יש רק כפתורי זום, **בלי** "התאמה למסך".
- האייקון: `web-src/src/features/map/MapView.tsx:15`
  ```tsx
  const FIT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';
  ```

**ה-CSS שלנו** – מעט מאוד, השאר הוא Leaflet כמו שהוא:

`web-src/src/styles/global.css:49-50`
```css
#map{position:absolute;inset:0;background:#2b3238;direction:ltr}
.leaflet-container{font-family:inherit}
```
`web-src/src/styles/global.css:191-192`
```css
.map-fit{display:grid !important;place-items:center}
.map-fit svg{width:16px;height:16px}
```
(`.place-map` ב-`global.css:215` זהה ל-`#map`.) `direction:ltr` שומר על הפינה השמאלית גם בממשק RTL.

**המראה בפועל = ברירת המחדל של `leaflet.css` בטלפון (`.leaflet-touch`):**
- קופסה (`.leaflet-bar`): מסגרת `2px solid rgba(0,0,0,0.2)`, `background-clip: padding-box`, בלי צל (בטלפון), רדיוס 4.
- כפתור: **30×30**, רקע לבן `#fff`, טקסט שחור, קו מפריד `1px solid #ccc`, רדיוס 2 בפינות החיצוניות. במחשב 26×26 עם צל `0 1px 5px rgba(0,0,0,0.65)`.
- `+` / `−`: `bold 18px 'Lucida Console', Monaco, monospace`, ובטלפון 22px.
- לחיצה/מיקוד: רקע `#f4f4f4`. בגבול הזום הכפתור מקבל `leaflet-disabled`: רקע `#f4f4f4`, טקסט `#bbb`.
- **אין התאמה למצב כהה** – הפקדים לבנים גם בכהה.
- מרווח הפקד מהפינה: `margin-left: 10px`, `margin-bottom: 10px` (ברירת המחדל של `.leaflet-left .leaflet-control` / `.leaflet-bottom .leaflet-control`).

### 7. גבולות ו-snap אחרי צביטה

אין קוד משלנו לזה. ההתנהגות כולה מהאפשרויות של Leaflet:
- **Snap:** `zoomSnap: 0.25`. כל סוף זום (צביטה, גלגלת, כפתור, `fitBounds`) עובר דרך `_limitZoom` של Leaflet, שמעגל לרבע הקרוב ואז חותך לטווח `minZoom`–`maxZoom`:
  ```js
  // leaflet-src.js 1.9.4, _limitZoom
  snap = Browser.any3d ? this.options.zoomSnap : 1;
  if (snap) { zoom = Math.round(zoom / snap) * snap; }
  return Math.max(min, Math.min(max, zoom));
  ```
  בסוף צביטה הזום "קופץ" באנימציה לרבע הקרוב.
- **גבולות זום בצביטה:** `bounceAtZoomLimits: true` (ברירת מחדל) – אפשר לצבוט מעבר ל-`minZoom`, ובשחרור המפה חוזרת. בהגדלה אין גבול (אין `maxZoom`).
- **`minZoom` ב-`MapView`:** חצי רמה מתחת ל"כל התמונה נכנסת" (או מתחת לזום ההתאמה, אם הוא קטן יותר). ב-`PlaceOnMap`: 0.
- **גבולות גרירה:** `maxBounds` = התמונה + 200 פיקסלים מכל צד. `maxBoundsViscosity: 0.8` – גרירה מחוץ לגבולות מרגישה "כבדה" (80% התנגדות). `setMaxBounds` רושם `moveend → _panInsideMaxBounds`, ולכן אחרי כל תזוזה או זום שהשאירו את התצוגה בחוץ, המפה גולשת בחזרה פנימה.
- **אינרציה:** ברירת המחדל של Leaflet (`inertia: true`) – גרירה מהירה ממשיכה לגלוש.

### 8. `PlaceOnMap`: הגרירה, ולחיצה על נקודה דהויה

- **הגרירה היא `draggable: true` של Leaflet** על `L.marker` רגיל. אין מימוש משלנו.
- המיקום מתעדכן **רק ב-`dragend`** (לא תוך כדי גרירה). אז הוא מעוגל לשלמים, נחתך לגבולות התמונה, הסמן "נצמד" למיקום המעוגל, ו-`moved` הופך ל-`true`.
- **לחיצה בכל מקום במפה** מעבירה את הסמן לשם (אותה פונקציה `update`).
- **נקודה דהויה:** נוצרה עם `interactive: false`, ולכן היא לא תופסת לחיצות. הלחיצה עוברת למפה, והסמן **עובר אל המקום שבו נלחץ** (בערך מרכז הנקודה הדהויה). אין כרטיס, אין tooltip.
- הנקודה שעורכים לא מצוירת כדהויה (`p.id === point?.id` מדולג).
- ה-hint ו"מחוץ למערך" מחושבים מ-`pos` (state), כלומר מתעדכנים רק אחרי שחרור או לחיצה.

`web-src/src/features/admin/PlaceOnMap.tsx:75-104`
```tsx
// מה שכבר קיים במערך, בצבע דהוי – כדי לראות מה כבר שם.
for (const p of points) {
  if (p.areaId !== area.id || p.id === point?.id) continue;
  const pl = layers.find((l) => l.id === p.layerId);
  if (!pl) continue;
  const o = markerOf(pl, p);
  L.marker(ll(p), {
    icon: L.divIcon({ className: '', html: pinHTML(o.color, o.icon, 'faint', o.fill), iconSize: [30, 30], iconAnchor: [15, 15] }),
    interactive: false,
  }).addTo(map);
}

const marker = L.marker(ll(pos), {
  draggable: true,
  zIndexOffset: 1000,
  title: draft.name,
  icon: L.divIcon({ className: '', html: pinHTML(m.color, m.icon, 'sel', m.fill), iconSize: [30, 30], iconAnchor: [15, 15] }),
}).addTo(map);

const update = (latlng: L.LatLng) => {
  const next = {
    x: Math.round(Math.min(W, Math.max(0, latlng.lng))),
    y: Math.round(Math.min(H, Math.max(0, H - latlng.lat))),
  };
  marker.setLatLng(ll(next));
  setPos(next);
  setMoved(true);
};
marker.on('dragend', () => update(marker.getLatLng()));
map.on('click', (e: L.LeafletMouseEvent) => update(e.latlng));
```
`.pin.faint{opacity:.5}` – `web-src/src/styles/global.css:219`.

---

## חלק ב: כללי

### 9. `ICON_PROPS`, ואייקונים שמוגדרים inline

**`ICON_PROPS` (לשוניות)** – `web-src/src/app/Shell.tsx:18`
```tsx
const ICON_PROPS = { viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 1.8, strokeLinecap: 'round', strokeLinejoin: 'round' } as const;
```
גודל בתצוגה: 22×22 (`nav.tabs button svg`, `global.css:44`). ה-paths של שש הלשוניות כבר בנספח ג של המפרט (`Shell.tsx:21-26`).

**אייקונים inline נוספים:**

| קובץ:שורה | שם | props | path | גודל בתצוגה |
|---|---|---|---|---|
| `app/ThemeToggle.tsx:3` | `ICON` (אותם ערכים כמו `ICON_PROPS`) | `viewBox 0 0 24 24`, `fill none`, `stroke currentColor`, `strokeWidth 1.8`, `linecap round`, `linejoin round` | שמש: `<circle cx="12" cy="12" r="4"/>` + `M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4L6 18M18 6l1.4-1.4` (שורה 13). ירח: `M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z` (שורה 15) | 20×20 (`.icon-btn svg`, `global.css:177`) |
| `features/map/MapView.tsx:13` | `CHEVRON_BACK` (כפתור "כל האתר") | `width 16`, `height 16`, `viewBox 0 0 16 16`, `fill none`, `stroke currentColor`, `strokeWidth 2`, `linecap round` (**בלי** linejoin) | `M6 3l5 5-5 5` (חץ ימינה = "אחורה" ב-RTL) | 16×16 |
| `features/map/MapView.tsx:14` | `CHEVRON_DOWN` (ליד שם המערך) | `viewBox 0 0 16 16`, `fill none`, `stroke currentColor`, `strokeWidth 2`, `linecap round`, `linejoin round` (בלי width/height) | `M4 6l4 4 4-4` | 16×16, בצבע `--muted` (`.area-switch svg`, `global.css:187`) |
| `features/map/MapView.tsx:15` | `FIT_ICON` (מחרוזת HTML) | `viewBox 0 0 24 24`, `fill none`, `stroke currentColor`, `stroke-width 2`, `linecap round`, `linejoin round` | `M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5` | 16×16 (`.map-fit svg`) |
| `features/reports/ReportView.tsx:113` | מצלמה ("הוספת תמונה") | `viewBox 0 0 24 24`, `fill none`, `stroke currentColor`, `strokeWidth 1.8`, `linejoin round` (**בלי** linecap) | `M4 8h3l2-3h6l2 3h3v11H4z` + `<circle cx="12" cy="13" r="3.5"/>` | 26×26 (`.add-photo svg`, `global.css:103`) |

**לא SVG, אבל נראים כאייקון:** `×` (טקסט) להסרת תמונה (`ReportView.tsx:109`) ולהסרת פרט (`PointForm.tsx:121`); `+` / `−` של Leaflet (טקסט, ראו 6); `+` בתחילת "+ הוספה", "+ משימה", "+ פרט נוסף", "+ רישום שומר".

אייקוני הסיכות (`ICONS` ב-`components/icons.tsx`) כבר בנספח ג של המפרט, כולם `viewBox 0 0 16 16` ולבנים.

### 10. `format.ts` ו-`shift.ts`

**`web-src/src/lib/format.ts:1-7`** (הקובץ המלא)
```ts
export const fmtDate = (d: Date) => d.toLocaleDateString('he-IL');
export const fmtTime = (d: Date) => d.toLocaleTimeString('he-IL', { hour: '2-digit', minute: '2-digit' });

/** אות ראשונה של השם הפרטי ושל שם המשפחה. */
export function initials(name: string): string {
  return name.split(' ').filter(Boolean).slice(0, 2).map((w) => w[0]).join('');
}
```

**`web-src/src/features/checklist/shift.ts:1-48`** (הקובץ המלא)
```ts
// משמרת אחת בלילה, 21:00–05:00. משמרת מזוהה לפי תאריך תחילתה (YYYY-MM-DD).
// כל מה שקורה לפני 12:00 בצהריים שייך ללילה של אתמול.
export const SHIFT_HOURS = '21:00–05:00';
const CUTOFF_HOUR = 12;

const pad = (n: number) => String(n).padStart(2, '0');
const toKey = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const fromKey = (key: string) => {
  const [y, m, d] = key.split('-').map(Number);
  return new Date(y, m - 1, d);
};

export function shiftKey(at = new Date()): string {
  const d = new Date(at);
  if (d.getHours() < CUTOFF_HOUR) d.setDate(d.getDate() - 1);
  return toKey(d);
}

export function addNights(key: string, n: number): string {
  const d = fromKey(key);
  d.setDate(d.getDate() + n);
  return toKey(d);
}

/** "7.10–8.10". טווח – להציג בתוך dir="ltr" כדי שלא יתהפך בעברית. */
export function shiftDates(key: string): string {
  const start = fromKey(key);
  const end = fromKey(addNights(key, 1));
  return `${start.getDate()}.${start.getMonth() + 1}–${end.getDate()}.${end.getMonth() + 1}`;
}

const DAY_LETTERS = ['א׳', 'ב׳', 'ג׳', 'ד׳', 'ה׳', 'ו׳', 'ש׳'];

/** יום ראשון של השבוע שבו מתחיל הלילה. */
export function weekStart(key: string): string {
  const d = fromKey(key);
  d.setDate(d.getDate() - d.getDay());
  return toKey(d);
}

/** שבעת הלילות של השבוע, מראשון עד שבת. */
export const weekNights = (start: string) => Array.from({ length: 7 }, (_, i) => addNights(start, i));

/** אות היום ותאריך קצר של תחילת הלילה: { day: 'ה׳', date: '8.10' }. */
export function nightLabel(key: string) {
  const d = fromKey(key);
  return { day: DAY_LETTERS[d.getDay()], date: `${d.getDate()}.${d.getMonth() + 1}` };
}
```

**פלט אמיתי** – הורץ עם Node 24 על הקבצים עצמם, אזור זמן `Asia/Jerusalem`:

| קלט (שעון מקומי) | `fmtDate` | `fmtTime` | `shiftKey` |
|---|---|---|---|
| 4.11.2026 21:30 | `4.11.2026` | `21:30` | `2026-11-04` |
| 5.11.2026 02:05 | `5.11.2026` | `02:05` | `2026-11-04` (לפני 12:00 → אתמול) |
| 31.12.2026 23:59 | `31.12.2026` | `23:59` | `2026-12-31` |
| 1.1.2027 11:59 | `1.1.2027` | `11:59` | `2026-12-31` |
| 1.1.2027 12:00 | `1.1.2027` | `12:00` | `2027-01-01` |

- `fmtDate`: יום וחודש **בלי אפס מוביל**, שנה מלאה, נקודות.
- `fmtTime`: 24 שעות, **עם** אפס מוביל בשעה (`02:05`). ב-Dart: `DateFormat('HH:mm')`.

| מפתח | `shiftDates` | `nightLabel` | `weekStart` | `addNights(+1)` | `addNights(-7)` |
|---|---|---|---|---|---|
| `2026-11-04` | `4.11–5.11` | `{day:'ד׳', date:'4.11'}` | `2026-11-01` | `2026-11-05` | `2026-10-28` |
| `2026-12-31` | `31.12–1.1` | `{day:'ה׳', date:'31.12'}` | `2026-12-27` | `2027-01-01` | `2026-12-24` |
| `2026-02-28` | `28.2–1.3` | `{day:'ש׳', date:'28.2'}` | `2026-02-22` | `2026-03-01` | `2026-02-21` |
| `2028-02-28` (שנה מעוברת) | `28.2–29.2` | `{day:'ב׳', date:'28.2'}` | `2028-02-27` | `2028-02-29` | `2028-02-21` |

`weekNights('2026-11-01')` = `["2026-11-01","2026-11-02","2026-11-03","2026-11-04","2026-11-05","2026-11-06","2026-11-07"]`.

`initials`: `"ישראל ישראלי"` → `"יי"`; `"משה"` → `"מ"`; `"  א  ב  ג "` → `"אב"` (רווחים כפולים מסוננים, רק שתי מילים ראשונות).

הערות להעברה ל-Dart:
- המקף ב-`shiftDates` וב-`SHIFT_HOURS` הוא **en dash** (`–`, U+2013), לא מקף רגיל.
- `DAY_LETTERS` משתמשים ב**גרש עברי** (`׳`, U+05F3), לא בגרש רגיל.
- `fromKey` בונה תאריך מקומי בחצות. ב-Dart: `DateTime(y, m, d)` (לא `DateTime.utc`), ואז `add(Duration(days: n))` **לא** מתאים בשעון קיץ – צריך `DateTime(y, m, d + n)`.
- `getDay()`: 0 = ראשון. ב-Dart `weekday`: 1 = שני … 7 = ראשון, כלומר `weekday % 7`.

### 11. Toast, Sheet ו-PhotoViewer: אנימציות, זמנים, ומה סוגר

**Toast** – `web-src/src/components/Toast.tsx:9-29`, CSS `global.css:135-136`
- **אנימציה: אין.** `display:none` ↔ `display:block` (מופיע ונעלם בבת אחת).
- **זמן:** 2,200ms. הודעה חדשה מחליפה את הטקסט ומאפסת את הטיימר.
- **סגירה:** רק הטיימר. לחיצה עליו לא סוגרת. גם מעבר לשונית לא.
- **מיקום:** `bottom: calc(84px + safe-area)`, ממורכז, z-index 1200 (מעל החלונית ומעל התמונה המוגדלת). `role="status"`.
```tsx
const onToast = (e: Event) => {
  setText((e as CustomEvent<string>).detail);
  setShow(true);
  clearTimeout(timer);
  timer = setTimeout(() => setShow(false), 2200);
};
```

**Sheet** – `web-src/src/components/Sheet.tsx:4-21`, CSS `global.css:70-75`
- **אנימציה:** רק החלונית: `transform: translateY(105%)` ↔ `none`, `transition: transform .22s ease`. עם `prefers-reduced-motion: reduce` – בלי אנימציה.
- **הרקע (backdrop): בלי אנימציה** – `display:none` ↔ `block`, `rgba(5,12,18,.45)`.
- **סגירה:** לחיצה על הרקע; `Escape` (מאזין על `document`, רק כשפתוח); וכל פעולה במסך שמשנה את `open` (למשל ב-`MapView` כל לחיצה על צ'יפ, ב-`Records` שמירה, מחיקה ו"המשך: סימון במפה").
- **אין** גרירה לסגירה. ה-`.grab` (40×4) קישוטי בלבד.
- **התוכן נשאר מרונדר כשסגור** (`inert`), ולכן הוא נראה בזמן שהחלונית יורדת. ב-`MapView` התוכן נשאר עד הפתיחה הבאה. ב-`ChecklistView` (`{editing && <TemplateEditor/>}`) התוכן נעלם מיד, והחלונית יורדת ריקה.
- `max-height: 82%`, גלילה פנימית, רוחב עד 720.
```tsx
useEffect(() => {
  if (!open) return;
  const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
  document.addEventListener('keydown', onKey);
  return () => document.removeEventListener('keydown', onKey);
}, [open, onClose]);
```

**PhotoViewer** – `web-src/src/components/PhotoViewer.tsx:4-17`, CSS `global.css:125-127`
- **אנימציה: אין.** `display:none` ↔ `flex`.
- **סגירה:** לחיצה **בכל מקום**, כולל על התמונה עצמה (`onClick` על המיכל); `Escape`.
- **אין** זום, גלילה או דפדוף בין תמונות.
- z-index 1100, רקע `rgba(0,0,0,.92)`, `padding:16px`, תמונה עם רדיוס 8 ו-`max-height:100%`.
- הוא מרונדר **בתוך** ה-Sheet של היומן (`ReportCard`). ראו פער 23 על `Escape`.

### 12. מצב ההתחלה של כל מסך, ומה מתאפס

**עיקרון:** `Shell` מרנדר את כל המסכים כל הזמן (`display:none` ללא פעילים). לכן **מעבר לשונית לא מאפס כלום** – גם לא חלונית פתוחה (היא תופיע פתוחה כשחוזרים). הכול מתאפס רק ביציאה (טעינת דף מחדש).

| מסך | `useState` בהתחלה | מה מתאפס ומתי |
|---|---|---|
| `Shell` (`app/Shell.tsx:31-32`) | `tab='map'`, `reportPreset=undefined` | `reportPreset` מתחלף ב-`openReport` מהצ'ק ליסט |
| `Login` (`auth/Login.tsx:29-31`) | `idNumber=''`, `err=notice` (מ-`takeNotice`), `busy=false` | `err` מתנקה בשליחה תקינה. בהצלחה `busy` נשאר `true` (המסך נעלם) |
| `SiteMapView` (`map/MapView.tsx:63-68, 129`) | `areaId=null`, `selLayers=∅`, `hiddenSubs=∅`, `point=null`, `mode='point'`, `sheetOpen=false`, `mapVersion=0` | ראו 1–3 ו-5. מעבר מערך סוגר את החלונית ושומר את השכבות |
| `ReportView` (`reports/ReportView.tsx:28-30`) | `draft=emptyDraft()` (`{type:null, note:'', alarm:false, alarmMode:null, photos:[]}`), `err=''`, `busy=false` | אחרי שליחה מוצלחת: `draft=emptyDraft()` (גם הסוג חוזר ל-null). החלפת סוג: `withType` + `err=''`. `preset` מהצ'ק ליסט: `withType` בלבד (**`err` לא מתנקה**) |
| `LogView` (`log/LogView.tsx:34, 38-41`) | `night=shiftKey()`, `typeFilter='all'`, `guardFilter='all'`, `selected=null`, `open=false` | החלפת לילה **לא מאפסת** את המסננים. `useShiftReports` חוזר ל-`null` ("טוען…") רק כשהשבוע משתנה |
| `ReportCard` (`log/LogView.tsx:154`) | `big=null` | `key={selected.id}` – מתאפס כשבוחרים דיווח אחר |
| `ChecklistView` (`checklist/ChecklistView.tsx:21, 26-27`) | `shift=shiftKey()`, `busyId=null`, `editing=false` | החלפת לילה: `useChecks` חוזר ל-`null`, ו**כל המסך** מוחלף ב"טוען…" לרגע (פער 26) |
| `TemplateEditor` (`checklist/TemplateEditor.tsx:19-21`) | `items=` עותק של הרשימה בזמן הפתיחה, `err=''`, `busy=false` | נבנה מחדש בכל פתיחה (`{editing && ...}`) |
| `UsersView` (`admin/UsersView.tsx:21-22`) | `mode=null`, `open=false` | — |
| `AddUserForm` (`admin/UserSheets.tsx:25-30`) | `name=''`, `idNumber=''`, `phone=''`, `role='guard'`, `err=''`, `busy=false` | `key={open ? 'open' : 'closed'}` – מתאפס בכל פתיחה |
| `UserCard` (`admin/UserSheets.tsx:81-88`) | `idNumber=null` (→ נטען מ-`userPrivate`), `savedPhone=''`, `phone=''`, `name=user.name`, `role=user.role`, `confirm=false`, `err=''`, `busy=false` | `key={uid-open}` – מתאפס בכל פתיחה. `confirm` מתאפס אחרי כל פעולה |
| `Records` (`admin/RecordsView.tsx:28-35`) | `areaFilter=null`, `layerFilter=∅`, `hiddenSubs=∅`, `editing=null`, `sheetOpen=false`, `err=''`, `busy=false` | `PointForm` עם `key` שכולל `sheetOpen` – `confirm` של המחיקה מתאפס בכל פתיחה. מעבר לשונית באמצע `PlaceOnMap` – המסך נשאר במיקום |
| `PointForm` (`admin/PointForm.tsx:67`) | `confirm=false` | ראו למעלה |
| `PlaceOnMap` (`admin/PlaceOnMap.tsx:37-46`) | `pos` = הנקודה הקיימת אם באותו מערך, אחרת מרכז המלבן התוחם / מרכז `focus`; `moved=false` | נבנה מחדש בכל כניסה לשלב `place` (פער 6) |
| `ErrorBoundary` | `failed=false` | הכפתור "טעינה מחדש של המסך" מחזיר ל-`false` |
| `Toaster` | `text=''`, `show=false` | — |
| `PwaControls` | `iosHelp=false` | — |

---

## חלק ג: פערים נוספים

התנהגויות שקיימות בקוד ולא מתוארות ב-`FLUTTER_MIGRATION.md`. לא חוזרים כאן על תקלות 1–8 שכבר מופיעות בסעיף 9 של המפרט. כולן **מקריאת קוד**, אלא אם נכתב אחרת. ליד כל אחת: **שמירה** (התנהגות נכונה, להעתיק) או **לשקול** (נראה כמו תקלה או חוסר).

### מפה

1. **כל פעולה בסרגל סוגרת את החלונית.** בחירת שכבה, תת-שכבה, "הכול" ומעבר מערך קוראים ל-`setSheetOpen(false)`. **שמירה.** `map/MapView.tsx:86-112`.
2. **מסגרת `sel` רק כשהכרטיס פתוח.** `selectedId` מוגדר רק כש-`sheetOpen && mode === 'point'`. סגירת הכרטיס מורידה את המסגרת מהסיכה. **שמירה.** `map/MapView.tsx:78, 246`.
3. **הכרטיס הוא צילום רגע.** `point` נשמר כאובייקט ב-state. אם הקב"ט עורך או מוחק את הנקודה בזמן שהכרטיס פתוח אצל שומר, הכרטיס מציג את הנתונים הישנים (הסיכה במפה כן מתעדכנת או נעלמת). **לשקול:** ב-Flutter לשמור `pointId` ולחפש בנתונים החיים. `map/MapView.tsx:66, 113-116, 260-281`.
4. **אין גבול להגדלה.** אין `maxZoom`, ול-`imageOverlay` אין גבול משלו. אפשר להגדיל בלי סוף. **לשקול** גבול (למשל זום 3). `map/MapView.tsx:139-142`.
5. **ב-`PlaceOnMap` אי אפשר להקטין מתחת לזום 0.** `minZoom` לא נקבע, ו-Leaflet משתמש ב-0. גם `fitBounds` נחתך ל-0. בטלפון צר (375), מערך רחב מ-~330 פיקסלים בתמונה (375 פחות ריפוד 24 מכל צד), וגם השטח החיצוני, לא נכנסים במלואם, ואי אפשר להתרחק. ב-`MapView` זה פתור ב-`setMinZoom(-5)` לפני ההתאמה. **לשקול:** ב-Flutter אותה התאמה בשני המסכים. `admin/PlaceOnMap.tsx:58-73`.
6. **"חזרה לטופס" מוחקת את המיקום שנבחר.** `PlaceOnMap` יורד מהעץ, ובכניסה הבאה `pos` מחושב מחדש ו-`moved=false`. בנקודה חדשה צריך לסמן שוב; בנקודה קיימת היא חוזרת למיקום השמור. **לשקול:** לשמור את המיקום בטיוטה. `admin/RecordsView.tsx:128`, `admin/PlaceOnMap.tsx:37-46`.
7. **`focusPoint` לא מזיז את המפה אם יש התאמה ממתינה** או שאין למיכל גודל – רק פותח את הכרטיס. **שמירה.** `map/MapView.tsx:120`.
8. **בחירה באותו מערך מ"מעבר למערך" לא מתאימה מחדש** (`areaId` לא השתנה). גם עדכון נתונים לא מתאים מחדש. רק "התאמה למסך" או מעבר למערך אחר. **שמירה.** `map/MapView.tsx:205`.
9. **הבחירה כוללת שכבות מחוץ למערך.** `selLayers` יכול להחזיק שכבות שאין להן נקודות במערך הנוכחי; "הכול" משפיע רק על `present` ומשאיר אותן. כשנכנסים למערך שיש בו את השכבות האלה, הן מוצגות מיד. **שמירה.** `map/MapView.tsx:72-73, 104-112`.
10. **"הכול" מאפס הסתרות של כל השכבות**, גם של שכבות שאינן במערך. **שמירה.** `map/MapView.tsx:111`.
11. **כל תתי-השכבה מוסתרות:** אם השכבה היחידה שנבחרה מוסתרת כולה, מופיעה ההודעה "בחרו שכבה כדי להציג אותה על המפה" (אף שהשכבה נבחרה), והכפתור "רשימה" נעלם. אם יש עוד שכבות, ברשימה מופיעה כותרת השכבה המוסתרת **בלי שורות**. **לשקול** הודעה מתאימה ולדלג על כותרת ריקה. `map/MapView.tsx:258, 287-300, 332`.
12. **מיון שונה בשני מסכים:** במפה `localeCompare(b.name, 'he')` (בלי `numeric`, כלומר "שער 10" לפני "שער 2"); בלשונית השכבות `{ numeric: true }`. **לשקול** לאחד. `map/MapView.tsx:77`, `admin/RecordsView.tsx:14`.
13. **צ'יפים של מערכים במסך האתר:** בלי `aria-pressed`, גלילה אופקית בשורה אחת (לא גלישה), והמספר הוא כל הנקודות במערך מכל השכבות. **שמירה.** `map/MapView.tsx:351-356`, `global.css:56`.
14. **תמונת המפה מתעדכנת רק בפתיחה הבאה.** אם התמונה כבר במטמון, היא מוצגת, והגרסה מהשרת **לא מוחלפת** באותו מסך (`show` מתעלם אחרי הפעם הראשונה). השרת כן מעדכן את המטמון, אז הגרסה החדשה תופיע אחרי פתיחה מחדש של האפליקציה. **שמירה או לשקול.** `map/data.ts:98-111`.
15. **שגיאה באחד המאזינים מפילה את כל המפה.** כל שגיאה ב-`maps`, `areas`, `layers` או `points` הופכת ל-`'error'`, ואין ניסיון חוזר עד פתיחה מחדש. **לשקול.** `map/data.ts:65, 81`.
16. **שורת "רשימה · N"** מוצגת רק כש-`shown.length > 0`. **שמירה.** `map/MapView.tsx:332`.
17. **סיכות נגישות במקלדת:** `keyboard: true` ו-`title` עם שם הנקודה (tooltip בעכבר). ב-Flutter: `Semantics(label: name)`. `map/MapView.tsx:247-248`.
18. **פקדי Leaflet לא משתנים במצב כהה** (לבנים תמיד), והגופן של +/− הוא `Lucida Console`. **לשקול** אם להעתיק. ראו תשובה 6.

### דיווחים

19. **אין הגבלה על מספר תמונות בטופס.** ה-Rules מתירים עד 20. דיווח עם 21 תמונות נכנס לתור, נדחה, ונתקע "ממתין לשליחה" (אותו מנגנון כמו תקלה 3). **לשקול** הגבלה ל-20 בטופס. `reports/ReportView.tsx:49-60, 151`; `firestore.rules` (`photos.size() <= 20`).
20. **אין הגבלת אורך להערה.** ל-`textarea` אין `maxLength`; ה-Rules מתירים עד 2,000 תווים. עם תמונות: נתקע בתור. בלי תמונות ועם קליטה: "לא הצלחנו לשמור את הדיווח. נסו שוב." בלי קליטה: נראה כנשלח, ונדחה בשקט כשחוזרת קליטה (Firestore מבטל את הכתיבה המקומית, והדיווח נעלם מהיומן). **לשקול** `maxLength: 2000`. `reports/ReportView.tsx:143`.
21. **דיווח מהלשונית "דיווח" מסמן גם משימה.** `itemForReport` רץ על כל סוג, כולל סיור: דיווח סיור מהטופס מסמן את משימת הסיור הראשונה שלא בוצעה, בדיוק כמו "ביצעתי סיור". **שמירה.** `reports/ReportView.tsx:73`, `checklist/data.ts:61-67`.
22. **"אין קליטה" כשיש קליטה.** `flushOutbox` מחזיר את הריצה הקיימת אם יש כזו (`running ??=`). אם הטיימר של הדקה או חזרה לאפליקציה בדיוק התחילו שליחה, הדיווח החדש לא נכלל בה, `isQueued` עדיין `true`, וההודעה היא "אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור". הוא יישלח בשליחה הבאה (עד דקה). **לשקול.** `reports/outbox.ts:66-81`, `reports/data.ts:89-90`.
23. **`Escape` בתמונה מוגדלת סוגר גם את הכרטיס.** גם `Sheet` וגם `PhotoViewer` מאזינים ל-`Escape` על `document`, ושניהם נסגרים יחד. ב-Flutter כפתור "חזרה" צריך לסגור רק את העליון. `components/Sheet.tsx:5-10`, `components/PhotoViewer.tsx:5-10`.
24. **תמונה שלא נטענה ביומן נשארת ריבוע ריק לא לחיץ**, בלי הודעה ובלי ניסיון חוזר (`.catch(() => {})`). **לשקול.** `reports/data.ts:154-160`, `log/LogView.tsx:173-175`.
25. **בחירת אותו קובץ שוב:** `e.target.value = ''` אחרי כל בחירה, כדי שאפשר יהיה לבחור שוב את אותה תמונה. הדחיסה רצה אחת אחת, וכל כישלון מקבל הודעה משלו. **שמירה.** `reports/ReportView.tsx:49-60`.

### יומן וצ'ק ליסט

26. **החלפת לילה בצ'ק ליסט מעלימה את כל המסך לרגע.** `useChecks` חוזר ל-`null`, והמסך כולו (כותרת וכפתורי לילה) מוחלף ב"טוען…" עד שמגיעים הנתונים. **לשקול** להשאיר את הכותרת. `checklist/ChecklistView.tsx:30-32`, `checklist/data.ts:31`.
27. **מעבר של 12:00 כשהאפליקציה פתוחה.** `tonight` מחושב בכל ציור, אבל `shift` / `night` נשארים על הלילה הקודם. בצ'ק ליסט: הלילה הקודם נחשב "עבר" (תגיות "לא בוצע", בלי כפתורים), ו**לשומר אין כפתורי לילה** – הוא תקוע עד שהאפליקציה נפתחת מחדש. ביומן: הלילה החדש מופיע בלוח ואפשר ללחוץ עליו. PWA בטלפון יכולה להישאר פתוחה ימים. **לשקול:** לעקוב אחרי הלילה הנוכחי כל עוד המשתמש לא בחר לילה אחר. `checklist/ChecklistView.tsx:20-22, 67-73`, `log/LogView.tsx:33-34`.
28. **סימון בלי קליטה מוצג מיד כ"בוצע", בלי "ממתין לשליחה".** "סימון בוצע" ו"ביצעתי סיור" נכתבים ל-Firestore, שמחזיק אותם במטמון; המאזין של `checks` רואה אותם מיד. "ממתין לשליחה" בצ'ק ליסט מגיע רק מהתור של הדיווחים עם תמונות. ביומן, דיווח סיור כזה **כן** מסומן "ממתין לשליחה" (`hasPendingWrites`). **לשקול** אחידות. `checklist/ChecklistView.tsx:78-91`, `checklist/data.ts:28-50`, `reports/data.ts:127`.
29. **היומן טוען מחדש רק כשהשבוע משתנה.** מעבר בין לילות באותו שבוע מיידי. **שמירה.** `reports/data.ts:109-132`.
30. **דיווחים שממתינים בתור מופיעים רק אצל מי ששלח**, עם השם הנוכחי שלו, ונספרים בלוח השבועי. ברגע שהדיווח מגיע מהשרת, העותק מהתור מסונן (לפי `id`). **שמירה.** `log/LogView.tsx:45-49`.
31. **רשימת השומרים לסינון** נבנית מהדיווחים של הלילה (לפני סינון הסוג), ממוינת לפי שם בעברית. לצ'יפים של השומרים אין נקודת צבע. **שמירה.** `log/LogView.tsx:52-53, 112-119`.
32. **סימונים של משימה שהוסרה** מוצגים גם בלילה הנוכחי, בסוף הרשימה, ולא רק בלילות קודמים. **שמירה.** `checklist/ChecklistView.tsx:38, 102-111`.
33. **עורך הרשימה עובד על עותק.** אם קב"ט אחר שומר בזמן העריכה, השמירה דורסת את השינויים שלו בלי אזהרה. **לשקול.** `checklist/TemplateEditor.tsx:19`.

### שכבות ושומרים

34. **המספרים על צ'יפי השכבות בלשונית "שכבות"** סופרים לפי המערך הנבחר, ולא מושפעים מהסתרת תתי-שכבה. **שמירה.** `admin/RecordsView.tsx:152`.
35. **"שינויים אחרונים" מציג שעה משוערת מיד.** `serverTimestamps: 'estimate'` – רשומה חדשה מקבלת את השעה המקומית עד שמגיעה שעת השרת. פעולה לא מוכרת מוצגת כמפתח הגולמי (`ACTION_NAMES[a.action] ?? a.action`). שגיאה מציגה רשימה ריקה, בלי הודעה. **שמירה.** `admin/data.ts:21-37`, `admin/UsersView.tsx:69`.
36. **הכרטיס של שומר נשאר פתוח אחרי שמירה**, ומתעדכן מהמאזין החי (`selected` נמצא ברשימה החיה). אם המשתמש נעלם מהרשימה, החלונית ריקה. **שמירה.** `admin/UsersView.tsx:30, 82-84`, `admin/UserSheets.tsx:116-125`.
37. **השוואת טלפון לפי נרמול:** `050-1234567` ו-`0501234567` נחשבים זהים, ולכן "שמירת שינויים" לא מופיע רק בגלל עיצוב. **שמירה.** `admin/UserSheets.tsx:101`.
38. **הפעלה מחדש בלחיצה אחת, השבתה בשתיים.** **שמירה.** `admin/UserSheets.tsx:127-133`.

### כללי

39. **חלונית שנשארה פתוחה בלשונית אחרת:** חלונית פתוחה נשארת פתוחה כשעוברים לשונית ומופיעה שוב כשחוזרים. המאזין שלה ל-`Escape` ממשיך לפעול גם כשהלשונית מוסתרת. ב-Flutter, עם `showModalBottomSheet` (מעל כל ה-`Scaffold`), החלונית תכסה גם את הלשוניות האחרות – **לשקול** לסגור אותה במעבר לשונית, או לשים אותה בתוך המסך. `app/Shell.tsx:81-83`.
40. **אין גרירה לסגירת חלונית.** ב-Flutter `showModalBottomSheet` מאפשר גרירה כברירת מחדל (`enableDrag: true`). **לשקול** אם זה רצוי.
41. **הרקע של החלונית מופיע בלי אנימציה**, רק החלונית עצמה מחליקה. ב-Flutter הרקע נכנס בהדרגה כברירת מחדל. הבדל קטן.

---

## על העותק (`web-src/`)

- הועתקו **42 קבצים** מ-`src/` (`.ts`, `.tsx`, `.css`) ו-`index.html`, באותו מבנה תיקיות. הושוו מול המקור (`diff -r`): זהים.
- **לא הוסר כלום**, כי לא נמצא בהם מידע אמיתי: אין קואורדינטות, ת.ז, טלפונים, שמות אנשים, מפתחות או ערכי `.env`. ההגדרות של Firebase נקראות ממשתני סביבה (`lib/firebase.ts:7-12`), והערכים עצמם לא בקוד.
- **שימו לב:** `lib/ids.ts` כולל את גזירת האימייל והסיסמה מהת.ז (`@guards.invalid`, `pkh-`). זה לא סוד לפי ההחלטה בפרויקט, והוא כבר מופיע במפרט (סעיף 3), ולכן נשאר.
- מה שמוזכר בקוד ונשאר: דוגמאות כלליות בממשק (`050-1234567` כטקסט עזר, "שער 2" בטקסט עזר של תקלה), ושמות סוגים כלליים ("ארונות אדומים" בהערה).
- לא הועתקו: `scripts/`, `public/`, `site-aerial.jpg`, `.env*`, `firestore.rules` (כבר קיים בפרויקט).

</div>
