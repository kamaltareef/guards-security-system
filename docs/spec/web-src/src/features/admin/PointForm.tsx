import { useState } from 'react';
import { Pin } from '../../components/icons';
import type { PointDraft as Draft } from '../map/data';
import type { Area, Layer, MapPoint } from '../map/types';

export type PointDraft = Draft;

// הפרטים שרלוונטיים לכל סוג. הקב"ט ממלא מה שידוע, ויכול להוסיף פרטים משלו.
const CHECKS = ['בדיקה אחרונה', 'בדיקה הבאה'];
const FIELDS: Record<string, string[]> = {
  cabinet: CHECKS,
  hose: CHECKS,
  cart: CHECKS,
  cannon: CHECKS,
  magnet: ['אזור כיסוי', 'שיוך ללוח אזעקה'],
  volume: ['אזור כיסוי', 'שיוך ללוח אזעקה'],
  laser: ['אזור כיסוי', 'שיוך ללוח אזעקה'],
  cam: ['סוג (מצלמה / שופר)', 'כיסוי', 'מקליט ב'],
  smoke: ['מחובר לרכזת', 'בדיקה אחרונה'],
  gate: ['סוג', 'הפעלה', 'פתיחה בחירום ובהפסקת חשמל', 'מצלמה / אינטרקום'],
};

const fieldsOf = (layer: Layer, subId: string | null) => FIELDS[subId ?? ''] ?? FIELDS[layer.id] ?? [];

/** שדות הסוג הנבחר, עם מה שכבר מולא. פרטים שלא שייכים לסוג נשמרים אם יש בהם תוכן. */
function withFields(layer: Layer, subId: string | null, details: Draft['details']): Draft['details'] {
  const names = fieldsOf(layer, subId);
  const known = names.map((k) => ({ k, v: details.find((d) => d.k === k)?.v ?? '' }));
  return [...known, ...details.filter((d) => !names.includes(d.k) && (d.k.trim() || d.v.trim()))];
}

export const emptyDraft = (layer: Layer, areaId: string | null): Draft => ({
  subId: null,
  areaId,
  name: '',
  desc: '',
  details: withFields(layer, null, []),
});

export const draftFromPoint = (p: MapPoint, layer: Layer): Draft => ({
  subId: p.subId ?? null,
  areaId: p.areaId,
  name: p.name,
  desc: p.desc,
  details: withFields(layer, p.subId ?? null, p.details),
});

export function validateDraft(d: Draft, layer: Layer): string {
  if (layer.subs?.length && !d.subId) return 'צריך לבחור סוג.';
  if (!d.areaId) return 'צריך לבחור באיזה מערך זה נמצא.';
  if (!d.name.trim()) return 'צריך לכתוב שם.';
  return '';
}

export function PointForm({ layer, areas, point, draft, err, busy, onChange, onPlace, onSave, onDelete }: {
  layer: Layer;
  areas: Area[];
  point: MapPoint | null;
  draft: Draft;
  err: string;
  busy: boolean;
  onChange: (d: Draft) => void;
  onPlace: () => void;
  onSave: () => void;
  onDelete: () => void;
}) {
  const [confirm, setConfirm] = useState(false);
  const update = (patch: Partial<Draft>) => onChange({ ...draft, ...patch });
  const setDetail = (i: number, patch: Partial<Draft['details'][number]>) =>
    update({ details: draft.details.map((d, j) => (j === i ? { ...d, ...patch } : d)) });
  const fixed = fieldsOf(layer, draft.subId);

  return (
    <div>
      <div className="card-head">
        <Pin color={layer.color} icon={layer.icon} />
        <div><h3>{point ? point.name : 'הוספה'}</h3><p>{layer.name}</p></div>
      </div>

      {layer.subs?.length ? (
        <div className="field">
          <span className="label">סוג</span>
          <div className="types">
            {layer.subs.map((s) => (
              <button key={s.id} type="button" className="type-btn" aria-pressed={draft.subId === s.id}
                onClick={() => update({ subId: s.id, details: withFields(layer, s.id, draft.details) })}>
                <Pin color={s.color ?? layer.color} icon={s.icon ?? layer.icon} fill={s.fill} />{s.name}
              </button>
            ))}
          </div>
        </div>
      ) : null}

      <div className="field">
        <span className="label">מערך</span>
        <div className="chips wrap" role="group" aria-label="בחירת מערך">
          {areas.map((a) => (
            <button key={a.id} type="button" className="chip" aria-pressed={draft.areaId === a.id} onClick={() => update({ areaId: a.id })}>{a.name}</button>
          ))}
        </div>
      </div>

      <div className="field">
        <label htmlFor="pointName">שם</label>
        <input type="text" id="pointName" autoComplete="off" maxLength={100} value={draft.name} onChange={(e) => update({ name: e.target.value })} />
      </div>
      <div className="field">
        <label htmlFor="pointDesc">תיאור (רשות)</label>
        <textarea id="pointDesc" maxLength={1000} value={draft.desc} onChange={(e) => update({ desc: e.target.value })} placeholder="איפה בדיוק, ומה חשוב לדעת?" />
      </div>

      {draft.details.map((d, i) => (fixed.includes(d.k) ? (
        <div className="field" key={d.k}>
          <label htmlFor={`detail${i}`}>{d.k} (רשות)</label>
          <input type="text" id={`detail${i}`} autoComplete="off" maxLength={300} value={d.v} onChange={(e) => setDetail(i, { v: e.target.value })} />
        </div>
      ) : (
        <div className="field detail-row" key={i}>
          <input type="text" aria-label="שם הפרט" placeholder="שם הפרט" autoComplete="off" maxLength={60} value={d.k} onChange={(e) => setDetail(i, { k: e.target.value })} />
          <input type="text" aria-label="תוכן הפרט" placeholder="תוכן" autoComplete="off" maxLength={300} value={d.v} onChange={(e) => setDetail(i, { v: e.target.value })} />
          <button type="button" className="ghost" aria-label="הסרת הפרט" onClick={() => update({ details: draft.details.filter((_, j) => j !== i) })}>×</button>
        </div>
      )))}
      <button type="button" className="ghost" style={{ marginBottom: 18 }} onClick={() => update({ details: [...draft.details, { k: '', v: '' }] })}>+ פרט נוסף</button>

      <div className="err" role="alert">{err}</div>
      {point ? (
        <div className="actions">
          <button className="primary" disabled={busy} onClick={onSave}>{busy ? 'שומר…' : 'שמירה'}</button>
          <button className="secondary" disabled={busy} onClick={onPlace}>שינוי המיקום במפה</button>
          <button className={'secondary danger'} disabled={busy} onClick={() => (confirm ? onDelete() : setConfirm(true))}>
            {confirm ? 'לחצו שוב לאישור המחיקה' : 'מחיקה'}
          </button>
        </div>
      ) : (
        <button className="primary" disabled={busy} onClick={onPlace}>המשך: סימון במפה</button>
      )}
    </div>
  );
}
