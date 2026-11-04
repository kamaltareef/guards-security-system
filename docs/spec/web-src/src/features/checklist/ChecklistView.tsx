import { useCallback, useState } from 'react';
import { Pin } from '../../components/icons';
import { Sheet } from '../../components/Sheet';
import { toast } from '../../components/Toast';
import { fmtTime } from '../../lib/format';
import type { Profile } from '../../lib/types';
import { emptyDraft, sendReport } from '../reports/data';
import { useOutbox } from '../reports/outbox';
import { REPORT_TYPES, type ReportType } from '../reports/types';
import { doneByItem, markDone, pendingItemIds, useChecks, useTemplate } from './data';
import { addNights, SHIFT_HOURS, shiftDates, shiftKey } from './shift';
import { TemplateEditor } from './TemplateEditor';
import type { ChecklistItem } from './types';

const DONE_COLOR = '#23915A';
const PLAIN_COLOR = '#8A97A3';

export function ChecklistView({ profile, onReport }: { profile: Profile; onReport: (type: ReportType) => void }) {
  const officer = profile.role === 'officer';
  const tonight = shiftKey();
  const [shift, setShift] = useState(tonight);
  const isCurrent = shift === tonight;
  const template = useTemplate();
  const checks = useChecks(shift);
  const pending = pendingItemIds(useOutbox(), shift);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [editing, setEditing] = useState(false);
  const closeEditor = useCallback(() => setEditing(false), []);

  if (!template || !checks) {
    return <div className="scroll"><h2 className="section-title">צ'ק ליסט משמרת</h2><div className="empty">טוען…</div></div>;
  }

  const done = doneByItem(checks);
  const items = template.items;
  const doneCount = items.filter((i) => done.has(i.id)).length;
  // סימונים של משימות שכבר הוסרו מהרשימה – עדיין מוצגים בלילות קודמים.
  const orphans = [...done.values()].filter((c) => !items.some((i) => i.id === c.itemId));

  async function act(item: ChecklistItem) {
    if (item.link === 'close' || item.link === 'open') return onReport(item.link);
    setBusyId(item.id);
    try {
      const result = item.link === 'patrol'
        ? await sendReport(profile, { ...emptyDraft(), type: 'patrol' }, item)
        : await markDone(profile, shift, item);
      toast(result === 'queued' ? 'אין קליטה. הסימון יישלח כשתחזור' : item.link === 'patrol' ? 'הסיור נרשם' : 'סומן כבוצע');
    } catch {
      toast('הסימון נכשל. נסו שוב.');
    }
    setBusyId(null);
  }

  const actionLabel = (item: ChecklistItem) =>
    item.link === 'close' || item.link === 'open' ? 'לדיווח עם תמונות' : item.link === 'patrol' ? 'ביצעתי סיור' : 'סימון בוצע';

  return (
    <div className="scroll">
      <div className="head-row">
        <h2 className="section-title">צ'ק ליסט משמרת</h2>
        {officer && <button className="ghost" onClick={() => setEditing(true)}>עריכת רשימה</button>}
      </div>
      <p className="lead">
        לילה <bdi dir="ltr">{shiftDates(shift)}</bdi>, <bdi dir="ltr">{SHIFT_HOURS}</bdi>. בוצעו {doneCount} מתוך {items.length}.
      </p>

      {officer && (
        <div className="chips filters" role="group" aria-label="בחירת לילה">
          <button className="chip" onClick={() => setShift(addNights(shift, -1))}>הלילה הקודם</button>
          <button className="chip" aria-pressed={isCurrent} onClick={() => setShift(tonight)}>הלילה</button>
          <button className="chip" disabled={isCurrent} onClick={() => setShift(addNights(shift, 1))}>הלילה הבא</button>
        </div>
      )}

      {!items.length && <div className="empty">אין משימות ברשימה.</div>}
      {items.map((item) => {
        const c = done.get(item.id);
        const waiting = !c && pending.has(item.id);
        const t = item.link ? REPORT_TYPES[item.link] : null;
        return (
          <div key={item.id} className="entry">
            {c ? <Pin color={DONE_COLOR} icon="check" /> : <Pin color={t?.color ?? PLAIN_COLOR} icon={t?.icon ?? 'task'} />}
            <div className="entry-main">
              <div className="entry-top"><b>{item.title}</b>{item.time && <time>{item.time}</time>}</div>
              {c && <p>{c.guardName}, {fmtTime(c.time)}</p>}
              {!c && !waiting && isCurrent && (item.link === 'close' || item.link === 'open') && <p>מסתמן אוטומטית כשנשלח הדיווח.</p>}
              <div className="tags">
                {c && <span className="tag ok">בוצע</span>}
                {c?.reportId && <span className="tag">דרך דיווח</span>}
                {waiting && <span className="tag">ממתין לשליחה</span>}
                {!c && !waiting && !isCurrent && <span className="tag off">לא בוצע</span>}
              </div>
              {!c && !waiting && isCurrent && (
                <button className="ghost" style={{ marginTop: 10 }} disabled={busyId === item.id} onClick={() => act(item)}>
                  {actionLabel(item)}
                </button>
              )}
            </div>
          </div>
        );
      })}
      {orphans.map((c) => (
        <div key={c.id} className="entry">
          <Pin color={DONE_COLOR} icon="check" />
          <div className="entry-main">
            <div className="entry-top"><b>{c.title}</b></div>
            <p>{c.guardName}, {fmtTime(c.time)}</p>
            <div className="tags"><span className="tag ok">בוצע</span><span className="tag">הוסרה מהרשימה</span></div>
          </div>
        </div>
      ))}

      {officer && (
        <Sheet open={editing} onClose={closeEditor}>
          {editing && <TemplateEditor profile={profile} items={items} onDone={closeEditor} />}
        </Sheet>
      )}
    </div>
  );
}
