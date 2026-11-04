import { useState, type CSSProperties } from 'react';
import { toast } from '../../components/Toast';
import type { Profile } from '../../lib/types';
import { REPORT_TYPES } from '../reports/types';
import { saveTemplate } from './data';
import type { ChecklistItem, ItemLink } from './types';

const LINKS: { value: ItemLink; label: string }[] = [
  { value: null, label: 'סימון בלבד' },
  { value: 'patrol', label: REPORT_TYPES.patrol.name },
  { value: 'close', label: REPORT_TYPES.close.name },
  { value: 'open', label: REPORT_TYPES.open.name },
];

const newId = () => `item-${Date.now().toString(36)}${Math.random().toString(36).slice(2, 5)}`;

/** עריכת רשימת המשימות של המשמרת (קב"ט). */
export function TemplateEditor({ profile, items: initial, onDone }: { profile: Profile; items: ChecklistItem[]; onDone: () => void }) {
  const [items, setItems] = useState<ChecklistItem[]>(initial);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  const update = (i: number, patch: Partial<ChecklistItem>) => setItems((list) => list.map((it, j) => (j === i ? { ...it, ...patch } : it)));
  const move = (i: number, d: -1 | 1) => setItems((list) => {
    const next = [...list];
    [next[i], next[i + d]] = [next[i + d], next[i]];
    return next;
  });
  const remove = (i: number) => setItems((list) => list.filter((_, j) => j !== i));
  const add = () => setItems((list) => [...list, { id: newId(), title: '', time: '', link: null }]);

  async function save() {
    const cleaned = items.map((it) => ({ ...it, title: it.title.trim(), time: it.time.trim() }));
    if (cleaned.some((it) => !it.title)) return setErr('לכל משימה צריך שם.');
    if (cleaned.some((it) => it.time && !/^([01]?\d|2[0-3]):[0-5]\d$/.test(it.time))) return setErr('שעה בפורמט 21:30, או ריק.');
    setErr('');
    setBusy(true);
    try {
      await saveTemplate(profile, cleaned);
      toast('הרשימה נשמרה');
      onDone();
    } catch {
      setErr('השמירה נכשלה. נסו שוב.');
      setBusy(false);
    }
  }

  return (
    <div>
      <h2 className="section-title">עריכת רשימה</h2>
      <p className="lead">אותה רשימה לכל לילה. השעה היא להכוונה בלבד.</p>

      {items.map((it, i) => (
        <div key={it.id} className="edit-item">
          <div className="edit-row">
            <input type="text" aria-label="שם המשימה" placeholder="שם המשימה" value={it.title}
              onChange={(e) => update(i, { title: e.target.value })} />
            <input type="text" className="digits edit-time" aria-label="שעה" placeholder="שעה" inputMode="numeric" maxLength={5}
              value={it.time} onChange={(e) => update(i, { time: e.target.value })} />
          </div>
          <div className="chips" role="group" aria-label="איך מסמנים">
            {LINKS.map((l) => (
              <button key={String(l.value)} type="button" className="chip" aria-pressed={it.link === l.value}
                style={l.value ? ({ '--c': REPORT_TYPES[l.value].color } as CSSProperties) : undefined}
                onClick={() => update(i, { link: l.value })}>
                {l.value && <span className="dot" />}{l.label}
              </button>
            ))}
          </div>
          <div className="edit-row edit-actions">
            <button type="button" className="ghost" disabled={i === 0} onClick={() => move(i, -1)} aria-label="העברה למעלה">למעלה</button>
            <button type="button" className="ghost" disabled={i === items.length - 1} onClick={() => move(i, 1)} aria-label="העברה למטה">למטה</button>
            <button type="button" className="ghost danger-text" onClick={() => remove(i)}>הסרה</button>
          </div>
        </div>
      ))}

      <button type="button" className="secondary" style={{ marginBottom: 18 }} onClick={add}>+ משימה</button>
      <div className="err" role="alert">{err}</div>
      <button className="primary" disabled={busy} onClick={save}>{busy ? 'שומר…' : 'שמירת הרשימה'}</button>
    </div>
  );
}
