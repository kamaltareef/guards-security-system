import { Fragment, useCallback, useEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import { Sheet } from '../../components/Sheet';
import { Pin, pinHTML } from '../../components/icons';
import { markerOf, useMapData, useMapImage } from './data';
import { showWhole, SubChips, toggleHidden } from './SubChips';
import type { Area, MapData, MapPoint, SubLayer, XY } from './types';

// הזרימה כמו ב-prototype.html: מפת אתר → מערך → שכבות → כרטיס נקודה.
// הבחירות (מערך ושכבות) בסרגל נפרד מעל המפה, כדי שלא יסתירו אותה.

const CHEVRON_BACK = <svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M6 3l5 5-5 5" /></svg>;
const CHEVRON_DOWN = <svg viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 6l4 4 4-4" /></svg>;
const FIT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';

const pointsLabel = (n: number) => (n === 1 ? 'נקודה אחת' : `${n} נקודות`);

export function MapView({ active }: { active: boolean }) {
  const data = useMapData();
  const site = data && typeof data === 'object' ? data : null;
  const image = useMapImage(site?.site.image);

  let message = '';
  if (data === 'missing') message = 'המפה עוד לא נטענה למערכת.';
  else if (data === 'error' || image === 'error') message = 'לא הצלחנו לטעון את המפה. בדקו את החיבור ונסו שוב.';
  else if (!site || !image) message = 'טוען מפה…';

  if (message) {
    return (
      <div className="map-page">
        <div className="map-panel"><div className="panel-row"><h2>מפה</h2></div><p className="panel-hint">{message}</p></div>
        <div className="map-area"><div id="map" /></div>
      </div>
    );
  }
  return <SiteMapView data={site!} image={image as string} active={active} />;
}

/** מתאים את התצוגה לגבולות, ולא מאפשר להתרחק יותר מדי מהתמונה (כמו fitTo באב-טיפוס). */
function fitTo(map: L.Map, bounds: L.LatLngBoundsExpression, imgBounds: L.LatLngBoundsExpression, pad: L.PointTuple) {
  map.invalidateSize();
  map.setMinZoom(-5);
  map.fitBounds(bounds, { padding: pad });
  const z = map.getBoundsZoom(imgBounds, false);
  map.setMinZoom(Math.min(z, map.getZoom()) - 0.5);
}

type SheetMode = 'point' | 'list' | 'areas';

function SiteMapView({ data, image, active }: { data: MapData; image: string; active: boolean }) {
  const { site, areas, layers, points } = data;
  const W = site.width;
  const H = site.height;
  const ll = useCallback(({ x, y }: XY): L.LatLngTuple => [H - y, x], [H]);

  const containerRef = useRef<HTMLDivElement>(null);
  const mapRef = useRef<L.Map | null>(null);
  const groupRef = useRef<L.LayerGroup | null>(null);
  const pendingFit = useRef(true);
  const fitRef = useRef(() => {});

  const [areaId, setAreaId] = useState<string | null>(null);
  const [selLayers, setSelLayers] = useState<Set<string>>(() => new Set());
  const [hiddenSubs, setHiddenSubs] = useState<Set<string>>(() => new Set());
  const [point, setPoint] = useState<MapPoint | null>(null);
  const [mode, setMode] = useState<SheetMode>('point');
  const [sheetOpen, setSheetOpen] = useState(false);

  const area = areas.find((a) => a.id === areaId) ?? null;
  const areaPoints = area ? points.filter((p) => p.areaId === area.id) : [];
  const present = layers.filter((l) => areaPoints.some((p) => p.layerId === l.id));
  const allOn = present.length > 0 && present.every((l) => selLayers.has(l.id));
  const layerOrder = (id: string) => layers.findIndex((l) => l.id === id);
  const shown = areaPoints
    .filter((p) => selLayers.has(p.layerId) && !(p.subId && hiddenSubs.has(p.subId)))
    .sort((a, b) => layerOrder(a.layerId) - layerOrder(b.layerId) || a.name.localeCompare(b.name, 'he'));
  const selectedId = sheetOpen && mode === 'point' ? point?.id : undefined;
  const countIn = (a: Area) => points.filter((p) => p.areaId === a.id).length;

  const closeSheet = useCallback(() => setSheetOpen(false), []);
  const openSheet = (m: SheetMode) => {
    setMode(m);
    setSheetOpen(true);
  };
  const openArea = (id: string | null) => {
    setSheetOpen(false);
    setAreaId(id);
  };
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
  const toggleAll = () => {
    setSheetOpen(false);
    setSelLayers((s) => {
      const next = new Set(s);
      present.forEach((l) => (allOn ? next.delete(l.id) : next.add(l.id)));
      return next;
    });
    setHiddenSubs(new Set());
  };
  const showPoint = (p: MapPoint) => {
    setPoint(p);
    openSheet('point');
  };
  /** מהרשימה: מקרבים אל הנקודה, כך שתישאר גלויה מעל הכרטיס, ופותחים אותו. */
  const focusPoint = (p: MapPoint) => {
    const map = mapRef.current;
    if (map && containerHasSize() && !pendingFit.current) {
      map.setView(ll(p), Math.max(map.getZoom(), 1), { animate: false });
      map.panBy([0, map.getSize().y * 0.22], { animate: false });
    }
    showPoint(p);
  };

  // יצירת המפה. Leaflet מודד את גודל המפה פעם אחת ושומר; אם היא נוצרת בלי גודל (האפליקציה נטענה ברקע,
  // מסך נעול, לשונית אחרת) המדידה נשארת 0 וכל ההתמקדות נכשלת. לכן יוצרים אותה רק כשיש לה גודל אמיתי.
  const [mapVersion, setMapVersion] = useState(0);
  const containerHasSize = () => {
    const el = containerRef.current;
    return !!el && el.clientWidth > 0 && el.clientHeight > 0;
  };
  useEffect(() => {
    const el = containerRef.current!;
    let map: L.Map | null = null;

    const create = () => {
      map = L.map(el, {
        crs: L.CRS.Simple, zoomSnap: 0.25, zoomControl: false, attributionControl: false,
        maxBounds: [[-200, -200], [H + 200, W + 200]], maxBoundsViscosity: 0.8,
      });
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
      L.imageOverlay(image, [[0, 0], [H, W]]).addTo(map);
      groupRef.current = L.layerGroup().addTo(map);
      mapRef.current = map;
      pendingFit.current = true;
      setMapVersion((v) => v + 1);
    };

    // שינויי גודל: הופעה ראשונה (יצירה), שינוי גובה הסרגל, וחזרה מלשונית אחרת.
    const ro = new ResizeObserver(() => {
      if (!containerHasSize()) return;
      if (!map) return create();
      map.invalidateSize({ pan: true, animate: false }); // שומר על המרכז כשהסרגל גדל (עוד שורת תתי-שכבה)
      if (pendingFit.current) fitRef.current();
    });
    ro.observe(el);
    if (containerHasSize()) create();

    return () => {
      ro.disconnect();
      map?.remove();
      mapRef.current = null;
      groupRef.current = null;
    };
  }, [image, W, H]);

  // התמקדות באתר או במערך. בלי גודל החישוב נותן NaN ו-Leaflet זורק שגיאה – אז דוחים עד שהמפה גלויה.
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

  // ציור פוליגונים ונקודות
  useEffect(() => {
    const group = groupRef.current;
    if (!group) return;
    group.clearLayers();

    if (!area) {
      for (const a of areas) {
        if (!a.poly) continue;
        L.polygon(a.poly.map(ll), { color: '#F2B705', weight: 2, fillColor: '#F2B705', fillOpacity: 0.12 })
          .on('click', () => openArea(a.id))
          .addTo(group);
      }
      return;
    }

    if (area.poly) {
      const outer: L.LatLngTuple[] = [[-2000, -2000], [-2000, W + 2000], [H + 2000, W + 2000], [H + 2000, -2000]];
      L.polygon([outer, area.poly.map(ll)], { stroke: false, fillColor: '#081018', fillOpacity: 0.62, interactive: false }).addTo(group);
      L.polygon(area.poly.map(ll), { color: '#F2B705', weight: 3, fill: false, interactive: false }).addTo(group);
    } else {
      for (const a of areas) {
        if (!a.poly) continue;
        L.polygon(a.poly.map(ll), { color: '#ffffff', weight: 1, opacity: 0.5, fillOpacity: 0, dashArray: '4 4' })
          .on('click', () => openArea(a.id))
          .addTo(group);
      }
    }

    for (const p of shown) {
      const layer = layers.find((l) => l.id === p.layerId);
      if (!layer) continue;
      const m = markerOf(layer, p);
      L.marker(ll(p), {
        icon: L.divIcon({ className: '', html: pinHTML(m.color, m.icon, p.id === selectedId ? 'sel' : '', m.fill), iconSize: [30, 30], iconAnchor: [15, 15] }),
        keyboard: true,
        title: p.name,
      })
        .on('click', () => showPoint(p))
        .addTo(group);
    }
  }, [area, areas, shown, layers, selectedId, mapVersion, ll, W, H]);

  let hint = '';
  if (!area) hint = 'לחצו על מבנה במפה או בחרו מערך';
  else if (!present.length) hint = 'עדיין לא הוגדרו נקודות במערך הזה';
  else if (!shown.length) hint = 'בחרו שכבה כדי להציג אותה על המפה';

  const pointLayer = point && layers.find((l) => l.id === point.layerId);
  const pointArea = point && areas.find((a) => a.id === point.areaId);
  const pointMarker = point && pointLayer ? markerOf(pointLayer, point) : null;

  let sheet: ReactNode = null;
  if (mode === 'point' && point && pointLayer && pointMarker) {
    sheet = (
      <>
        <div className="card-head">
          <Pin color={pointMarker.color} icon={pointMarker.icon} fill={pointMarker.fill} />
          <div><h3>{point.name}</h3><p>{pointMarker.subName ?? pointLayer.name}{pointArea ? `, ${pointArea.name}` : ''}</p></div>
        </div>
        {point.status === 'demo' && <p className="demo-note">נקודה לדוגמה. המיקום והפרטים יוחלפו במידע אמיתי מהקב"ט.</p>}
        {point.status === 'partial' && <p className="demo-note">המיקום אמיתי. הפרטים יושלמו לפי המידע מהקב"ט.</p>}
        {point.desc && <p className="desc">{point.desc}</p>}
        {point.details.length > 0 && (
          <dl className="facts">
            {point.details.map(({ k, v }, i) => <Fragment key={i}><dt>{k}</dt><dd>{v}</dd></Fragment>)}
          </dl>
        )}
      </>
    );
  } else if (mode === 'list' && area) {
    sheet = (
      <>
        <h2 className="section-title">{area.name}</h2>
        <p className="lead">{pointsLabel(shown.length)} בשכבות שנבחרו. לחיצה מראה את הנקודה במפה.</p>
        {present.filter((l) => selLayers.has(l.id)).map((l) => (
          <Fragment key={l.id}>
            <div className="day">{l.name}</div>
            {shown.filter((p) => p.layerId === l.id).map((p) => (
              <button key={p.id} className="entry" onClick={() => focusPoint(p)}>
                <Pin {...markerOf(l, p)} />
                <div className="entry-main">
                  <div className="entry-top"><b>{p.name}</b></div>
                  {p.desc && <p>{p.desc}</p>}
                </div>
              </button>
            ))}
          </Fragment>
        ))}
      </>
    );
  } else if (mode === 'areas') {
    sheet = (
      <>
        <h2 className="section-title">מעבר למערך</h2>
        <p className="lead">השכבות שבחרתם נשמרות גם במערך הבא.</p>
        <button className="entry" aria-current={!area} onClick={() => openArea(null)}>
          <div className="entry-main"><div className="entry-top"><b>כל האתר</b></div></div>
        </button>
        {areas.map((a) => (
          <button key={a.id} className="entry" aria-current={a.id === areaId} onClick={() => openArea(a.id)}>
            <div className="entry-main">
              <div className="entry-top"><b>{a.name}</b></div>
              <p>{countIn(a) ? pointsLabel(countIn(a)) : 'אין עדיין נקודות'}</p>
            </div>
          </button>
        ))}
      </>
    );
  }

  return (
    <div className="map-page">
      <div className="map-panel">
        {area ? (
          <div className="panel-row">
            <button className="back" aria-label="חזרה לכל האתר" onClick={() => openArea(null)}>{CHEVRON_BACK}כל האתר</button>
            <button className="area-switch" aria-label={`${area.name}, מעבר למערך אחר`} onClick={() => openSheet('areas')}>
              <h2>{area.name}</h2>{CHEVRON_DOWN}
            </button>
            {shown.length > 0 && <button className="ghost" onClick={() => openSheet('list')}>רשימה · {shown.length}</button>}
          </div>
        ) : (
          <div className="panel-row"><h2>כל האתר</h2></div>
        )}

        {area ? (
          present.length > 0 && (
            <div className="chips" role="group" aria-label="בחירת שכבות">
              <button className="chip" aria-pressed={allOn} onClick={toggleAll}>הכול</button>
              {present.map((l) => (
                <button key={l.id} className="chip" aria-pressed={selLayers.has(l.id)} style={{ '--c': l.color } as CSSProperties}
                  onClick={() => toggleLayer(l.id)}>
                  <span className="dot" />{l.name}<span className="count">{areaPoints.filter((p) => p.layerId === l.id).length}</span>
                </button>
              ))}
            </div>
          )
        ) : (
          <div className="chips" role="group" aria-label="בחירת מערך">
            {areas.map((a) => (
              <button key={a.id} className="chip" onClick={() => openArea(a.id)}>
                {a.name}{countIn(a) > 0 && <span className="count">{countIn(a)}</span>}
              </button>
            ))}
          </div>
        )}
        {area && present.filter((l) => selLayers.has(l.id)).map((l) => (
          <SubChips key={l.id} layer={l} points={areaPoints} hidden={hiddenSubs} onToggle={toggleSubs} />
        ))}
        {hint && <p className="panel-hint">{hint}</p>}
      </div>

      <div className="map-area"><div id="map" ref={containerRef} /></div>

      <Sheet open={sheetOpen} onClose={closeSheet}>{sheet}</Sheet>
    </div>
  );
}
