import { useEffect, useState } from 'react';
import {
  collection, deleteDoc, doc, getDocFromCache, getDocFromServer, onSnapshot, serverTimestamp, setDoc,
  type Bytes, type DocumentData,
} from 'firebase/firestore';
import { db } from '../../lib/firebase';
import type { Profile } from '../../lib/types';
import type { Area, Layer, MapData, MapPoint, SiteMap } from './types';

const byOrder = (a: { order: number }, b: { order: number }) => a.order - b.order;

/** הסימון של נקודה: לפי תת-השכבה שלה, ואם אין – לפי השכבה. */
export const markerOf = (layer: Layer, p: { subId?: string }) => {
  const sub = layer.subs?.find((s) => s.id === p.subId);
  return { color: sub?.color ?? layer.color, icon: sub?.icon ?? layer.icon, fill: sub?.fill, subName: sub?.name };
};

/** מה שהקב"ט ממלא בטופס הנקודה. */
export type PointDraft = {
  subId: string | null;
  areaId: string | null;
  name: string;
  desc: string;
  details: { k: string; v: string }[];
};

/** בלי קליטה Firestore לא נכשל אלא מחכה ושולח אחר כך – אז לא מחכים לו ('queued'). */
async function commitWrite(write: Promise<void>): Promise<'sent' | 'queued'> {
  if (!navigator.onLine) {
    write.catch(() => {});
    return 'queued';
  }
  await write;
  return 'sent';
}

/** קב"ט: הוספה או עדכון של נקודה (ראו validPoint ב-firestore.rules). נקודה ששמר קב"ט כבר לא "לדוגמה". */
export function savePoint(me: Profile, id: string | null, layerId: string, d: PointDraft, x: number, y: number) {
  const ref = id ? doc(db, 'points', id) : doc(collection(db, 'points'));
  return commitWrite(setDoc(ref, {
    areaId: d.areaId,
    layerId,
    ...(d.subId ? { subId: d.subId } : {}),
    x,
    y,
    name: d.name.trim(),
    desc: d.desc.trim(),
    details: d.details.map(({ k, v }) => ({ k: k.trim(), v: v.trim() })).filter(({ k, v }) => k && v),
    updatedBy: me.uid,
    updatedAt: serverTimestamp(),
  }));
}

export const deletePoint = (id: string) => commitWrite(deleteDoc(doc(db, 'points', id)));

/** כל נתוני המפה, בזמן אמת. 'missing' – המפה עוד לא נטענה למערכת (scripts/seed-map.mjs). */
export function useMapData(): MapData | null | 'missing' | 'error' {
  const [site, setSite] = useState<SiteMap | null | 'missing'>(null);
  const [areas, setAreas] = useState<Area[] | null>(null);
  const [layers, setLayers] = useState<Layer[] | null>(null);
  const [points, setPoints] = useState<MapPoint[] | null>(null);
  const [error, setError] = useState(false);

  useEffect(() => {
    const fail = () => setError(true);
    const list = <T,>(name: string, set: (v: T[]) => void) =>
      onSnapshot(collection(db, name), (s) => set(s.docs.map((d) => ({ id: d.id, ...d.data() }) as T)), fail);
    const unsubs = [
      // includeMetadataChanges – אחרת אישור השרת ש"המפה לא קיימת" לא מגיע, והמסך נתקע ב"טוען מפה".
      onSnapshot(doc(db, 'maps', 'site'), { includeMetadataChanges: true }, (s) => {
        if (!s.exists() && s.metadata.fromCache) return;
        setSite(s.exists() ? ({ id: s.id, ...(s.data() as DocumentData) } as SiteMap) : 'missing');
      }, fail),
      list<Area>('areas', (v) => setAreas(v.sort(byOrder))),
      list<Layer>('layers', (v) => setLayers(v.sort(byOrder))),
      list<MapPoint>('points', setPoints),
    ];
    return () => unsubs.forEach((u) => u());
  }, []);

  if (error) return 'error';
  if (site === 'missing') return 'missing';
  if (!site || !areas || !layers || !points) return null;
  return { site, areas, layers, points };
}

/**
 * תמונת מפה כ-object URL. נשמרת ב-Firestore (mapImages/{id}), כי התוכנית החינמית לא כוללת Storage.
 * קודם מהמטמון במכשיר (עובד בלי קליטה), ובמקביל רענון מהשרת.
 */
export function useMapImage(path: string | undefined): string | null | 'error' {
  const [url, setUrl] = useState<string | null | 'error'>(null);

  useEffect(() => {
    if (!path) return;
    let cancelled = false;
    let objectUrl: string | undefined;
    const show = (data: Bytes | undefined) => {
      if (cancelled || objectUrl || !data) return;
      objectUrl = URL.createObjectURL(new Blob([data.toUint8Array() as Uint8Array<ArrayBuffer>], { type: 'image/jpeg' }));
      setUrl(objectUrl);
    };

    (async () => {
      try {
        show((await getDocFromCache(doc(db, path))).get('data'));
      } catch { /* עוד לא במטמון */ }
      try {
        show((await getDocFromServer(doc(db, path))).get('data'));
      } catch { /* בלי קליטה – נשארים עם המטמון */ }
      if (!cancelled && !objectUrl) setUrl('error');
    })();

    return () => {
      cancelled = true;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [path]);

  return url;
}
