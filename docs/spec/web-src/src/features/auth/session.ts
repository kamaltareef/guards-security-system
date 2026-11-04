import { useEffect, useState } from 'react';
import { onAuthStateChanged, signOut } from 'firebase/auth';
import { clearIndexedDbPersistence, doc, onSnapshot, terminate, type DocumentData } from 'firebase/firestore';
import { auth, db } from '../../lib/firebase';
import type { Profile } from '../../lib/types';
import { clearOutbox } from '../reports/outbox';

const NOTICE_KEY = 'pkh_notice';

export type Session = { status: 'loading' } | { status: 'signedOut' } | { status: 'ready'; profile: Profile };

export function toProfile(uid: string, d: DocumentData): Profile {
  return { uid, name: d.name, role: d.role, active: d.active === true };
}

/** המשתמש המחובר, מתעדכן בזמן אמת. משתמש שהושבת מנותק מיד. */
export function useSession(): Session {
  const [session, setSession] = useState<Session>({ status: 'loading' });

  useEffect(() => {
    let unsubProfile: (() => void) | undefined;
    const unsubAuth = onAuthStateChanged(auth, (user) => {
      unsubProfile?.();
      unsubProfile = undefined;
      if (!user) {
        setSession({ status: 'signedOut' });
        return;
      }
      unsubProfile = onSnapshot(
        doc(db, 'users', user.uid),
        // בלי includeMetadataChanges, אישור השרת ש"אין מסמך" לא מגיע בכלל (המטמון כבר אמר אותו דבר) – והמסך נתקע בטעינה.
        { includeMetadataChanges: true },
        (snap) => {
          // בלי רשת המטמון עוד ריק, לחכות לשרת לפני שמחליטים שהמשתמש לא קיים.
          if (!snap.exists() && snap.metadata.fromCache) return;
          const profile = snap.exists() ? toProfile(user.uid, snap.data()) : null;
          if (!profile?.active) {
            void signOutAndClear('המשתמש לא פעיל. לפרטים פנו לקב"ט.');
            return;
          }
          setSession({ status: 'ready', profile });
        },
        () => void signOutAndClear('אין הרשאה. התחברו מחדש.'),
      );
    });
    return () => {
      unsubAuth();
      unsubProfile?.();
    };
  }, []);

  return session;
}

/** יציאה, כולל מחיקת המידע שנשמר במכשיר. ההודעה תוצג במסך הכניסה. */
export async function signOutAndClear(notice?: string) {
  if (notice) {
    try { sessionStorage.setItem(NOTICE_KEY, notice); } catch { /* אין אחסון – מוותרים על ההודעה */ }
  }
  await signOut(auth).catch(() => {});
  await terminate(db).catch(() => {});
  await clearIndexedDbPersistence(db).catch(() => {});
  await clearOutbox();
  location.reload();
}

export function takeNotice(): string {
  try {
    const n = sessionStorage.getItem(NOTICE_KEY) ?? '';
    sessionStorage.removeItem(NOTICE_KEY);
    return n;
  } catch {
    return '';
  }
}
