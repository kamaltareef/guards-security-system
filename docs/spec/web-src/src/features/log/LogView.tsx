import { useCallback, useState, type CSSProperties } from 'react';
import { Pin } from '../../components/icons';
import { PhotoViewer } from '../../components/PhotoViewer';
import { Sheet } from '../../components/Sheet';
import { fmtDate, fmtTime } from '../../lib/format';
import type { Profile } from '../../lib/types';
import { addNights, nightLabel, shiftDates, shiftKey, weekNights, weekStart } from '../checklist/shift';
import { usePhotoUrls, useShiftReports } from '../reports/data';
import { useOutbox, type OutboxEntry } from '../reports/outbox';
import { ALARM_MODES, REPORT_TYPES, TYPE_ORDER, type Report, type ReportType } from '../reports/types';

const photosLabel = (n: number) => (n === 1 ? 'תמונה אחת' : `${n} תמונות`);
const countLabel = (n: number) => (n === 0 ? 'אין דיווחים' : n === 1 ? 'דיווח אחד' : `${n} דיווחים`);

/** דיווח שממתין בתור בטלפון, בצורה של דיווח רגיל ביומן. */
const fromOutbox = (e: OutboxEntry, profile: Profile): Report => ({
  id: e.id,
  type: e.type,
  guardUid: e.guardUid,
  guardName: profile.name,
  time: new Date(e.clientTime),
  shift: e.shift,
  note: e.note,
  alarm: e.alarm,
  alarmMode: e.alarmMode ?? null,
  photos: e.photos.map((p) => ({ path: '', w: p.w, h: p.h })),
  pending: true,
  localPhotos: e.photos.map((p) => p.blob),
});

// כמו renderLog באב-טיפוס, אבל יומן אחד משותף לכל השומרים, ומדפדפים בו בלוח שבועי: כל יום בלוח הוא לילה (משמרת).
export function LogView({ profile }: { profile: Profile }) {
  const tonight = shiftKey();
  const [night, setNight] = useState(tonight);
  const nights = weekNights(weekStart(night));
  const reports = useShiftReports(nights[0], nights[6]);
  const outbox = useOutbox();
  const [typeFilter, setTypeFilter] = useState<ReportType | 'all'>('all');
  const [guardFilter, setGuardFilter] = useState<string>('all');
  const [selected, setSelected] = useState<Report | null>(null);
  const [open, setOpen] = useState(false);
  const close = useCallback(() => setOpen(false), []);

  const sent = Array.isArray(reports) ? reports : [];
  const queued = outbox
    .filter((e) => e.guardUid === profile.uid && nights.includes(e.shift) && !sent.some((r) => r.id === e.id))
    .map((e) => fromOutbox(e, profile));
  const weekReports = [...queued, ...sent];
  const countOf = (k: string) => weekReports.filter((r) => r.shift === k).length;

  const nightReports = weekReports.filter((r) => r.shift === night).sort((a, b) => b.time.getTime() - a.time.getTime());
  const guards = [...new Map(nightReports.map((r) => [r.guardUid, r.guardName])).entries()]
    .sort((a, b) => a[1].localeCompare(b[1], 'he'));
  const list = nightReports
    .filter((r) => typeFilter === 'all' || r.type === typeFilter)
    .filter((r) => guardFilter === 'all' || r.guardUid === guardFilter);

  const goWeek = (n: -1 | 1) => {
    const target = addNights(night, 7 * n);
    setNight(target > tonight ? tonight : target);
  };
  const isThisWeek = nights.includes(tonight);
  const label = nightLabel(night);

  let empty = '';
  if (Array.isArray(reports) && !list.length) {
    if (nightReports.length) empty = 'אין דיווחים שמתאימים לסינון.';
    else if (night === tonight) empty = 'עדיין אין דיווחים הלילה. דיווח חדש נשלח מהלשונית "דיווח".';
    else empty = 'אין דיווחים בלילה הזה.';
  }

  return (
    <div className="scroll">
      <h2 className="section-title">יומן משמרת</h2>
      <p className="lead">יומן משותף לכל השומרים. כל יום בלוח הוא לילה אחד.</p>

      <div className="week-nav">
        <button className="ghost" onClick={() => goWeek(-1)}>השבוע הקודם</button>
        <span>שבוע <bdi dir="ltr">{nightLabel(nights[0]).date}–{nightLabel(nights[6]).date}</bdi></span>
        <button className="ghost" disabled={isThisWeek} onClick={() => goWeek(1)}>השבוע הבא</button>
      </div>
      <div className="week" role="group" aria-label="בחירת לילה">
        {nights.map((k) => {
          const n = countOf(k);
          const { day, date } = nightLabel(k);
          const future = k > tonight;
          return (
            <button key={k} aria-pressed={k === night} disabled={future} className={k === tonight ? 'tonight' : undefined}
              aria-label={`לילה ${shiftDates(k)}, ${countLabel(n)}`} onClick={() => setNight(k)}>
              <small>{day}</small>
              <b>{date}</b>
              <span className="week-count">{future ? '' : n || '–'}</span>
            </button>
          );
        })}
      </div>

      <div className="day">
        {night === tonight ? 'הלילה' : `לילה ${label.day}`}, <bdi dir="ltr">{shiftDates(night)}</bdi>
        {Array.isArray(reports) && ` · ${countLabel(nightReports.length)}`}
      </div>

      <div className="chips filters" role="group" aria-label="סינון לפי סוג">
        <button className="chip" aria-pressed={typeFilter === 'all'} onClick={() => setTypeFilter('all')}>הכול</button>
        {TYPE_ORDER.map((k) => (
          <button key={k} className="chip" aria-pressed={typeFilter === k} style={{ '--c': REPORT_TYPES[k].color } as CSSProperties}
            onClick={() => setTypeFilter(k)}>
            <span className="dot" />{REPORT_TYPES[k].name}
          </button>
        ))}
      </div>
      {guards.length > 1 && (
        <div className="chips filters" role="group" aria-label="סינון לפי שומר">
          <button className="chip" aria-pressed={guardFilter === 'all'} onClick={() => setGuardFilter('all')}>כל השומרים</button>
          {guards.map(([uid, name]) => (
            <button key={uid} className="chip" aria-pressed={guardFilter === uid} onClick={() => setGuardFilter(uid)}>{name}</button>
          ))}
        </div>
      )}

      {reports === null && <div className="empty">טוען…</div>}
      {reports === 'error' && <div className="empty">לא הצלחנו לטעון את היומן.</div>}
      {empty && <div className="empty">{empty}</div>}
      {list.map((r) => {
        const t = REPORT_TYPES[r.type];
        return (
          <button key={r.id} className="entry" onClick={() => { setSelected(r); setOpen(true); }}>
            <Pin color={t.color} icon={t.icon} />
            <div className="entry-main">
              <div className="entry-top"><b>{t.name}</b><time>{fmtTime(r.time)}</time></div>
              {r.note && <p>{r.note}</p>}
              <div className="tags">
                <span className="tag">{r.guardUid === profile.uid ? 'אני' : r.guardName}</span>
                {r.photos.length > 0 && <span className="tag">{photosLabel(r.photos.length)}</span>}
                {t.alarm && r.alarm && <span className="tag ok">{t.alarm}{r.alarmMode ? ` · ${ALARM_MODES[r.alarmMode]}` : ''}</span>}
                {r.pending && <span className="tag">ממתין לשליחה</span>}
              </div>
            </div>
          </button>
        );
      })}

      <Sheet open={open} onClose={close}>
        {selected && <ReportCard key={selected.id} report={selected} />}
      </Sheet>
    </div>
  );
}

// כמו showReport באב-טיפוס.
function ReportCard({ report: r }: { report: Report }) {
  const t = REPORT_TYPES[r.type];
  const urls = usePhotoUrls(r.photos.map((p) => p.path), r.localPhotos);
  const [big, setBig] = useState<string | null>(null);
  const closeBig = useCallback(() => setBig(null), []);

  return (
    <>
      <div className="card-head">
        <Pin color={t.color} icon={t.icon} />
        <div><h3>{t.name}</h3><p>{r.guardName}, {fmtDate(r.time)} בשעה {fmtTime(r.time)}</p></div>
      </div>
      {t.alarm && (
        <dl className="facts" style={{ marginBottom: 14 }}>
          <dt>{t.alarm}</dt><dd>{r.alarm ? 'כן' : 'לא סומן'}</dd>
          {r.alarmMode && <><dt>סוג דריכה</dt><dd>{ALARM_MODES[r.alarmMode]}</dd></>}
        </dl>
      )}
      {r.note && <p className="desc">{r.note}</p>}
      {r.photos.length > 0 && (
        <div className="photos">
          {urls.map((u, i) => (
            <button key={i} className="photo" style={{ border: 0, padding: 0 }} disabled={!u} onClick={() => u && setBig(u)}>
              {u && <img src={u} alt={`תמונה ${i + 1}`} />}
            </button>
          ))}
        </div>
      )}
      <PhotoViewer src={big} onClose={closeBig} />
    </>
  );
}
