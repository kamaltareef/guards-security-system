import { useEffect, useRef, useState, type ChangeEvent } from 'react';
import { Pin } from '../../components/icons';
import { toast } from '../../components/Toast';
import type { Profile } from '../../lib/types';
import { itemForReport, pendingItemIds, useChecks, useTemplate } from '../checklist/data';
import { shiftKey } from '../checklist/shift';
import { emptyDraft, sendReport, validateDraft, type Draft } from './data';
import { useOutbox } from './outbox';
import { compressPhoto } from './photos';
import { ALARM_MODE_ORDER, ALARM_MODES, REPORT_TYPES, TYPE_ORDER, type ReportType } from './types';

/** בקשה מבחוץ (מהצ'ק ליסט) לפתוח את הטופס על סוג מסוים. n מתחלף בכל בקשה. */
export type ReportPreset = { type: ReportType; n: number };

/**
 * החלפת סוג: מה שלא שייך לסוג החדש לא עובר איתו. תמונות נשארות רק בסוג שיש בו תמונות
 * (סיור עם תמונות נדחה ב-Rules ונתקע בתור), וסימון האזעקה מתאפס כי המשמעות שלו אחרת בכל סוג.
 */
function withType(d: Draft, type: ReportType): Draft {
  if (d.type === type) return d;
  const keep = REPORT_TYPES[type].photos;
  if (!keep) d.photos.forEach((p) => URL.revokeObjectURL(p.url));
  return { ...d, type, alarm: false, alarmMode: null, photos: keep ? d.photos : [] };
}

// כמו renderReport באב-טיפוס: טופס אחד, השומר בוחר סוג, והשדות משתנים לפי הסוג.
export function ReportView({ profile, preset }: { profile: Profile; preset?: ReportPreset }) {
  const [draft, setDraft] = useState<Draft>(emptyDraft);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);
  const template = useTemplate();
  const checks = useChecks(shiftKey());
  const outbox = useOutbox();

  useEffect(() => {
    if (preset) setDraft((d) => withType(d, preset.type));
  }, [preset]);

  const t = draft.type ? REPORT_TYPES[draft.type] : null;
  const noteRequired = draft.type === 'incident' || draft.type === 'problem';
  const update = (patch: Partial<Draft>) => setDraft((d) => ({ ...d, ...patch }));

  const chooseType = (type: ReportType) => {
    setErr('');
    setDraft((d) => withType(d, type));
  };

  async function addPhotos(e: ChangeEvent<HTMLInputElement>) {
    const files = [...(e.target.files ?? [])];
    e.target.value = '';
    for (const f of files) {
      try {
        const photo = await compressPhoto(f);
        setDraft((d) => ({ ...d, photos: [...d.photos, photo] }));
      } catch {
        toast('לא הצלחנו לטעון את התמונה');
      }
    }
  }

  const removePhoto = (i: number) => {
    URL.revokeObjectURL(draft.photos[i].url);
    update({ photos: draft.photos.filter((_, j) => j !== i) });
  };

  async function send() {
    const problem = validateDraft(draft);
    if (problem) return setErr(problem);
    setErr('');
    setBusy(true);
    try {
      const item = itemForReport(template, checks, pendingItemIds(outbox, shiftKey()), draft.type!);
      const result = await sendReport(profile, draft, item);
      draft.photos.forEach((p) => URL.revokeObjectURL(p.url));
      setDraft(emptyDraft());
      if (result === 'queued') toast('אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור');
      else toast(item ? `הדיווח נשלח, "${item.title}" סומן בצ'ק ליסט` : 'הדיווח נשלח');
    } catch {
      // הגענו לכאן רק אם אפילו השמירה בטלפון נכשלה.
      setErr('לא הצלחנו לשמור את הדיווח. נסו שוב.');
    }
    setBusy(false);
  }

  return (
    <div className="scroll">
      <h2 className="section-title">דיווח חדש</h2>
      <p className="lead">השם שלך והשעה נרשמים אוטומטית.</p>

      <div className="field">
        <span className="label">סוג דיווח</span>
        <div className="types">
          {TYPE_ORDER.map((k) => (
            <button key={k} className="type-btn" aria-pressed={draft.type === k} onClick={() => chooseType(k)}>
              <Pin color={REPORT_TYPES[k].color} icon={REPORT_TYPES[k].icon} />{REPORT_TYPES[k].name}
            </button>
          ))}
        </div>
      </div>

      {t?.photos && (
        <div className="field">
          <span className="label">תמונות{noteRequired ? ' (רשות)' : ''}</span>
          <div className="photos">
            {draft.photos.map((p, i) => (
              <div key={p.url} className="photo">
                <img src={p.url} alt={`תמונה ${i + 1}`} />
                <button onClick={() => removePhoto(i)} aria-label="הסרת תמונה">×</button>
              </div>
            ))}
            <button className="add-photo" onClick={() => fileRef.current?.click()}>
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round"><path d="M4 8h3l2-3h6l2 3h3v11H4z" /><circle cx="12" cy="13" r="3.5" /></svg>
              הוספת תמונה
            </button>
          </div>
        </div>
      )}

      {t?.alarm && (
        <div className="field">
          <label className="check">
            <input type="checkbox" checked={draft.alarm} onChange={(e) => update({ alarm: e.target.checked, alarmMode: null })} />
            {t.alarm}
          </label>
          {t.alarmModes && draft.alarm && (
            <div className="check-group" role="radiogroup" aria-label="סוג הדריכה">
              {ALARM_MODE_ORDER.map((m) => (
                <label key={m} className="check">
                  <input type="radio" name="alarmMode" checked={draft.alarmMode === m} onChange={() => update({ alarmMode: m })} />
                  {ALARM_MODES[m]}
                </label>
              ))}
            </div>
          )}
        </div>
      )}

      {t && (
        <>
          <div className="field">
            <label htmlFor="note">{draft.type === 'problem' ? 'מה הבעיה?' : `הערה${noteRequired ? '' : ' (רשות)'}`}</label>
            <textarea id="note" value={draft.note} onChange={(e) => update({ note: e.target.value })}
              placeholder={draft.type === 'problem' ? 'מה לא תקין ואיפה? (למשל: שער 2 לא נסגר עד הסוף)' : draft.type === 'incident' ? 'מה קרה ואיפה?' : 'משהו שכדאי לדעת?'} />
          </div>
          <div className="err" role="alert">{err}</div>
          <button className="primary" disabled={busy} onClick={send}>{busy ? 'שולח…' : 'שליחת דיווח'}</button>
        </>
      )}

      <input ref={fileRef} type="file" accept="image/*" multiple hidden onChange={addPhotos} />
    </div>
  );
}
