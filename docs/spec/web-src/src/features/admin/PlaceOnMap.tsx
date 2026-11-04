import { useEffect, useRef, useState } from 'react';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import { pinHTML } from '../../components/icons';
import { markerOf, useMapImage, type PointDraft } from '../map/data';
import type { Layer, MapData, MapPoint, XY } from '../map/types';

const inPoly = ({ x, y }: XY, poly: XY[]) => {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const a = poly[i];
    const b = poly[j];
    if ((a.y > y) !== (b.y > y) && x < ((b.x - a.x) * (y - a.y)) / (b.y - a.y) + a.x) inside = !inside;
  }
  return inside;
};

/** מסך מלא: מיקום ידני של הנקודה על מפת המערך, עם הסימון של הסוג. גוררים את הסימון או לוחצים במפה. */
export function PlaceOnMap({ data, layer, draft, point, busy, err, onBack, onSave }: {
  data: MapData;
  layer: Layer;
  draft: PointDraft;
  point: MapPoint | null;
  busy: boolean;
  err: string;
  onBack: () => void;
  onSave: (x: number, y: number) => void;
}) {
  const { site, areas, layers, points } = data;
  const image = useMapImage(site.image);
  const area = areas.find((a) => a.id === draft.areaId)!;
  const W = site.width;
  const H = site.height;
  const containerRef = useRef<HTMLDivElement>(null);

  // נקודה קיימת באותו מערך נשארת במקומה. חדשה מתחילה באמצע המערך.
  const [pos, setPos] = useState<XY>(() => {
    if (point && point.areaId === area.id) return { x: point.x, y: point.y };
    if (area.poly) {
      const xs = area.poly.map((p) => p.x);
      const ys = area.poly.map((p) => p.y);
      return { x: Math.round((Math.min(...xs) + Math.max(...xs)) / 2), y: Math.round((Math.min(...ys) + Math.max(...ys)) / 2) };
    }
    return { x: Math.round((site.focus.x1 + site.focus.x2) / 2), y: Math.round((site.focus.y1 + site.focus.y2) / 2) };
  });
  const [moved, setMoved] = useState(false);

  const m = markerOf(layer, { subId: draft.subId ?? undefined });

  useEffect(() => {
    const el = containerRef.current;
    if (!el || typeof image !== 'string') return;
    const ll = ({ x, y }: XY): L.LatLngTuple => [H - y, x];
    let map: L.Map | null = null;

    // כמו ב-MapView: Leaflet נוצר רק כשלמיכל יש גודל.
    const create = () => {
      map = L.map(el, {
        crs: L.CRS.Simple, zoomSnap: 0.25, zoomControl: false, attributionControl: false,
        maxBounds: [[-200, -200], [H + 200, W + 200]], maxBoundsViscosity: 0.8,
      });
      L.control.zoom({ position: 'bottomleft', zoomInTitle: 'הגדלה', zoomOutTitle: 'הקטנה' }).addTo(map);
      L.imageOverlay(image, [[0, 0], [H, W]]).addTo(map);

      if (area.poly) {
        const outer: L.LatLngTuple[] = [[-2000, -2000], [-2000, W + 2000], [H + 2000, W + 2000], [H + 2000, -2000]];
        L.polygon([outer, area.poly.map(ll)], { stroke: false, fillColor: '#081018', fillOpacity: 0.62, interactive: false }).addTo(map);
        L.polygon(area.poly.map(ll), { color: '#F2B705', weight: 3, fill: false, interactive: false }).addTo(map);
        map.fitBounds(L.latLngBounds(area.poly.map(ll)), { padding: [24, 24] });
      } else {
        const f = site.focus;
        map.fitBounds([[H - f.y2, f.x1], [H - f.y1, f.x2]], { padding: [6, 6] });
      }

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
    };

    const ro = new ResizeObserver(() => {
      if (el.clientWidth === 0 || el.clientHeight === 0) return;
      if (!map) create();
      else map.invalidateSize({ pan: true, animate: false });
    });
    ro.observe(el);

    return () => {
      ro.disconnect();
      map?.remove();
    };
    // נוצר פעם אחת לכל כניסה למסך. המיקום נשמר ב-state, והסמן מתעדכן ישירות.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [image]);

  const outside = area.poly ? !inPoly(pos, area.poly) : false;
  // נקודה חדשה חייבת מיקום שנבחר בפועל. קיימת יכולה להישאר איפה שהיא.
  const needsMove = !moved && !(point && point.areaId === area.id);

  let hint = needsMove ? 'לחצו במפה במקום הנכון, או גררו את הסימון.' : 'אפשר להמשיך לדייק, ואז לשמור.';
  if (outside) hint = 'הסימון מחוץ למערך. אפשר לשמור, אבל כדאי לבדוק.';
  if (image === 'error') hint = 'לא הצלחנו לטעון את המפה.';

  return (
    <div className="place-page">
      <div className="map-panel">
        <div className="panel-row">
          <h2>{draft.name.trim()} · {area.name}</h2>
        </div>
        <p className={`panel-hint${outside ? ' danger-text' : ''}`}>{hint}</p>
      </div>
      <div className="map-area"><div className="place-map" ref={containerRef} /></div>
      <div className="place-actions">
        <div className="err" role="alert">{err}</div>
        <div className="place-buttons">
          <button className="secondary" disabled={busy} onClick={onBack}>חזרה לטופס</button>
          <button className="primary" disabled={busy || needsMove} onClick={() => onSave(pos.x, pos.y)}>{busy ? 'שומר…' : 'שמירה'}</button>
        </div>
      </div>
    </div>
  );
}
