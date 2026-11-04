import { useEffect, useState, type FormEvent } from 'react';
import { doc, getDoc } from 'firebase/firestore';
import { toast } from '../../components/Toast';
import { createUser, errorMessage, setUserActive, updateUser } from '../../lib/api';
import { db } from '../../lib/firebase';
import { initials } from '../../lib/format';
import { normalizeIsraeliId, normalizeIsraeliMobile } from '../../lib/ids';
import { ROLE_NAMES, type Profile, type Role } from '../../lib/types';

/** 0501234567 → 050-1234567 */
const fmtPhone = (p: string) => `${p.slice(0, 3)}-${p.slice(3)}`;

function RolePicker({ value, onChange, disabled }: { value: Role; onChange: (r: Role) => void; disabled?: boolean }) {
  return (
    <div className="roles">
      {(['guard', 'officer'] as const).map((r) => (
        <button key={r} type="button" className="type-btn" aria-pressed={value === r} disabled={disabled}
          onClick={() => onChange(r)}>{ROLE_NAMES[r]}</button>
      ))}
    </div>
  );
}

export function AddUserForm({ me, onDone }: { me: Profile; onDone: (name: string) => void }) {
  const [name, setName] = useState('');
  const [idNumber, setIdNumber] = useState('');
  const [phone, setPhone] = useState('');
  const [role, setRole] = useState<Role>('guard');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault();
    const n = name.trim();
    const id = normalizeIsraeliId(idNumber);
    const mobile = normalizeIsraeliMobile(phone);
    if (n.length < 2) return setErr('יש להזין שם מלא.');
    if (!id) return setErr('מספר תעודת הזהות לא תקין.');
    if (!mobile) return setErr('מספר הנייד לא תקין (05X-XXXXXXX).');
    setErr('');
    setBusy(true);
    try {
      await createUser(me, { name: n, idNumber: id, phone: mobile, role });
      onDone(n);
    } catch (e) {
      setErr(errorMessage(e));
      setBusy(false);
    }
  }

  return (
    <form onSubmit={submit} noValidate>
      <h2 className="section-title">רישום שומר</h2>
      <p className="lead">מרגע הרישום אפשר להיכנס עם תעודת הזהות.</p>
      <div className="field">
        <label htmlFor="newName">שם מלא</label>
        <input type="text" id="newName" autoComplete="off" value={name} onChange={(e) => setName(e.target.value)} />
      </div>
      <div className="field">
        <label htmlFor="newId">תעודת זהות</label>
        <input type="text" id="newId" className="digits" inputMode="numeric" autoComplete="off" maxLength={9}
          value={idNumber} onChange={(e) => setIdNumber(e.target.value)} />
      </div>
      <div className="field">
        <label htmlFor="newPhone">טלפון נייד</label>
        <input type="text" id="newPhone" className="digits" inputMode="tel" autoComplete="off" maxLength={14}
          placeholder="050-1234567" value={phone} onChange={(e) => setPhone(e.target.value)} />
      </div>
      <div className="field">
        <span className="label">תפקיד</span>
        <RolePicker value={role} onChange={setRole} />
      </div>
      <div className="err" role="alert">{err}</div>
      <button className="primary" disabled={busy}>{busy ? 'רושם…' : 'רישום'}</button>
    </form>
  );
}

export function UserCard({ user, me }: { user: Profile; me: Profile }) {
  const isMe = user.uid === me.uid;
  const [idNumber, setIdNumber] = useState<string | null>(null);
  const [savedPhone, setSavedPhone] = useState('');
  const [phone, setPhone] = useState('');
  const [name, setName] = useState(user.name);
  const [role, setRole] = useState<Role>(user.role);
  const [confirm, setConfirm] = useState(false);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    getDoc(doc(db, 'userPrivate', user.uid))
      .then((s) => {
        setIdNumber(s.get('idNumber') ?? '—');
        const p = s.get('phone') ?? '';
        setSavedPhone(p);
        setPhone(p ? fmtPhone(p) : '');
      })
      .catch(() => setIdNumber('—'));
  }, [user.uid]);

  const phoneChanged = (normalizeIsraeliMobile(phone) ?? phone.trim()) !== savedPhone;
  const changed = name.trim() !== user.name || role !== user.role || phoneChanged;

  async function run(action: () => Promise<void>) {
    setErr('');
    setBusy(true);
    try {
      await action();
    } catch (e) {
      setErr(errorMessage(e));
    }
    setBusy(false);
    setConfirm(false);
  }

  const save = () => {
    if (name.trim().length < 2) return setErr('יש להזין שם מלא.');
    const mobile = normalizeIsraeliMobile(phone);
    if (phone.trim() && !mobile) return setErr('מספר הנייד לא תקין (05X-XXXXXXX).');
    run(async () => {
      await updateUser(me, user, { name: name.trim(), role, ...(phoneChanged ? { phone: mobile ?? '' } : {}) });
      if (phoneChanged) setSavedPhone(mobile ?? '');
      toast('הפרטים נשמרו');
    });
  };

  const toggleActive = () => {
    if (user.active && !confirm) return setConfirm(true);
    run(async () => {
      await setUserActive(me, user, !user.active);
      toast(user.active ? 'המשתמש הושבת' : 'המשתמש הופעל מחדש');
    });
  };

  return (
    <div>
      <div className="card-head">
        <span className="avatar" aria-hidden="true">{initials(user.name)}</span>
        <div>
          <h3>{user.name}</h3>
          <p>{ROLE_NAMES[user.role]}{user.active ? '' : ', לא פעיל'}</p>
        </div>
      </div>
      <dl className="facts" style={{ marginBottom: 18 }}>
        <dt>תעודת זהות</dt><dd className="digits" style={{ textAlign: 'start' }}>{idNumber ?? '…'}</dd>
        <dt>טלפון</dt>
        <dd className="digits" style={{ textAlign: 'start' }}>
          {savedPhone ? <a href={`tel:${savedPhone}`}>{fmtPhone(savedPhone)}</a> : idNumber ? 'לא נרשם' : '…'}
        </dd>
      </dl>

      <div className="field">
        <label htmlFor="editName">שם מלא</label>
        <input type="text" id="editName" autoComplete="off" value={name} onChange={(e) => setName(e.target.value)} />
      </div>
      <div className="field">
        <label htmlFor="editPhone">טלפון נייד</label>
        <input type="text" id="editPhone" className="digits" inputMode="tel" autoComplete="off" maxLength={14}
          placeholder="050-1234567" value={phone} onChange={(e) => setPhone(e.target.value)} />
      </div>
      <div className="field">
        <span className="label">תפקיד</span>
        <RolePicker value={role} onChange={setRole} disabled={isMe} />
      </div>
      <div className="err" role="alert">{err}</div>
      {changed && <button className="primary" disabled={busy} onClick={save}>שמירת שינויים</button>}

      {isMe ? (
        <p className="lead" style={{ marginTop: 18 }}>את התפקיד וההשבתה של עצמך משנה קב"ט אחר.</p>
      ) : (
        <div className="actions">
          <button className={`secondary${user.active ? ' danger' : ''}`} disabled={busy} onClick={toggleActive}>
            {!user.active ? 'הפעלה מחדש' : confirm ? 'לחצו שוב לאישור השבתה' : 'השבתה (חוסם גישה מיד)'}
          </button>
        </div>
      )}
    </div>
  );
}
