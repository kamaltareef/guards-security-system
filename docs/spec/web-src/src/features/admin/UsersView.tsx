import { useCallback, useState } from 'react';
import { Sheet } from '../../components/Sheet';
import { fmtDate, fmtTime, initials } from '../../lib/format';
import { ROLE_NAMES, type AuditAction, type Profile } from '../../lib/types';
import { toast } from '../../components/Toast';
import { AddUserForm, UserCard } from './UserSheets';
import { useAudit, useUsers } from './data';

type Mode = { kind: 'add' } | { kind: 'user'; uid: string };

const ACTION_NAMES: Record<AuditAction, string> = {
  'user.create': 'רישום',
  'user.update': 'עדכון פרטים',
  'user.deactivate': 'השבתה',
  'user.activate': 'הפעלה מחדש',
};

export function UsersView({ me }: { me: Profile }) {
  const users = useUsers();
  const audit = useAudit();
  const [mode, setMode] = useState<Mode | null>(null);
  const [open, setOpen] = useState(false);

  const show = (m: Mode) => { setMode(m); setOpen(true); };
  const close = useCallback(() => setOpen(false), []);

  const list = Array.isArray(users) ? users : [];
  const active = list.filter((u) => u.active);
  const inactive = list.filter((u) => !u.active);
  const selected = mode?.kind === 'user' ? list.find((u) => u.uid === mode.uid) : undefined;

  const row = (u: Profile) => (
    <button key={u.uid} className="entry" onClick={() => show({ kind: 'user', uid: u.uid })}>
      <span className="avatar" aria-hidden="true">{initials(u.name)}</span>
      <div className="entry-main">
        <div className="entry-top"><b>{u.name}</b></div>
        <div className="tags">
          <span className="tag">{ROLE_NAMES[u.role]}</span>
          {u.uid === me.uid && <span className="tag">אני</span>}
          {!u.active && <span className="tag off">לא פעיל</span>}
        </div>
      </div>
    </button>
  );

  return (
    <div className="scroll">
      <div className="head-row">
        <h2 className="section-title">שומרים</h2>
        <button className="ghost" onClick={() => show({ kind: 'add' })}>+ רישום שומר</button>
      </div>
      <p className="lead">רק מי שרשום כאן יכול להיכנס למערכת.</p>

      {users === null && <div className="empty">טוען…</div>}
      {users === 'error' && <div className="empty">לא הצלחנו לטעון את רשימת השומרים.</div>}
      {active.length > 0 && <div className="day">פעילים ({active.length})</div>}
      {active.map(row)}
      {inactive.length > 0 && <div className="day">לא פעילים ({inactive.length})</div>}
      {inactive.map(row)}

      {audit.length > 0 && (
        <>
          <div className="day" style={{ marginTop: 28 }}>שינויים אחרונים</div>
          <ul className="audit">
            {audit.map((a) => {
              const at = a.at?.toDate();
              return (
                <li key={a.id}>
                  <span><b>{ACTION_NAMES[a.action] ?? a.action}</b>: {a.targetName} <span style={{ color: 'var(--muted)' }}>(על ידי {a.actorName})</span></span>
                  {at && <time>{fmtDate(at)} {fmtTime(at)}</time>}
                </li>
              );
            })}
          </ul>
        </>
      )}

      <Sheet open={open} onClose={close}>
        {mode?.kind === 'add' && (
          <AddUserForm key={open ? 'open' : 'closed'} me={me} onDone={(name) => { close(); toast(`${name} נרשם/ה`); }} />
        )}
        {mode?.kind === 'user' && selected && (
          <UserCard key={`${selected.uid}-${open}`} user={selected} me={me} />
        )}
      </Sheet>
    </div>
  );
}
