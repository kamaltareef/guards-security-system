import { useEffect, useState, type FormEvent } from 'react';
import { signInWithEmailAndPassword } from 'firebase/auth';
import { applyUpdate, useNeedRefresh } from '../../app/pwa';
import { auth } from '../../lib/firebase';
import { errorMessage } from '../../lib/api';
import { idToEmail, idToPassword, normalizeIsraeliId } from '../../lib/ids';
import { takeNotice } from './session';

function loginError(e: unknown): string {
  switch ((e as { code?: string }).code) {
    case 'auth/invalid-credential':
    case 'auth/wrong-password':
    case 'auth/user-not-found':
    case 'auth/invalid-email':
      return 'תעודת הזהות לא רשומה במערכת. לרישום פנו לקב"ט.';
    case 'auth/user-disabled':
      return 'המשתמש לא פעיל. לפרטים פנו לקב"ט.';
    case 'auth/too-many-requests':
      return 'יותר מדי ניסיונות. נסו שוב בעוד כמה דקות.';
    default:
      return errorMessage(e);
  }
}

// נקרא פעם אחת בטעינת הדף (היציאה טוענת את הדף מחדש), ולא בתוך הקומפוננטה – StrictMode מריץ אותה פעמיים.
const notice = takeNotice();

export function Login() {
  const [idNumber, setIdNumber] = useState('');
  const [err, setErr] = useState(notice);
  const [busy, setBusy] = useState(false);
  const needRefresh = useNeedRefresh();

  // במסך הכניסה אין עבודה שתלך לאיבוד – גרסה חדשה נטענת מיד (בתוך האפליקציה יש כפתור "עדכון").
  useEffect(() => {
    if (needRefresh) void applyUpdate();
  }, [needRefresh]);

  async function submit(e: FormEvent) {
    e.preventDefault();
    const id = normalizeIsraeliId(idNumber);
    if (!id) return setErr('מספר תעודת הזהות לא תקין.');
    setErr('');
    setBusy(true);
    try {
      await signInWithEmailAndPassword(auth, idToEmail(id), idToPassword(id));
    } catch (e) {
      setErr(loginError(e));
      setBusy(false);
    }
  }

  return (
    <div id="login">
      <form className="login-box" onSubmit={submit} noValidate>
        <div className="brand-mark" />
        <h1>מערכת שומרים<br />בית האריזה</h1>
        <p className="lead">כניסה עם תעודת זהות. רק מי שהקב"ט רשם יכול להיכנס.</p>
        <div className="field">
          <label htmlFor="idNumber">תעודת זהות</label>
          <input type="text" id="idNumber" className="digits" inputMode="numeric" autoComplete="username"
            maxLength={9} value={idNumber} onChange={(e) => setIdNumber(e.target.value)} />
        </div>
        <div className="err" role="alert">{err}</div>
        <button className="primary" disabled={busy}>{busy ? 'מתחבר…' : 'כניסה'}</button>
      </form>
    </div>
  );
}
