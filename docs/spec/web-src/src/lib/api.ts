import { deleteApp, initializeApp } from 'firebase/app';
import {
  connectAuthEmulator, createUserWithEmailAndPassword, inMemoryPersistence, initializeAuth, signInWithEmailAndPassword,
} from 'firebase/auth';
import { collection, deleteField, doc, getDoc, serverTimestamp, writeBatch, type WriteBatch } from 'firebase/firestore';
import { AUTH_EMULATOR, db, firebaseConfig, useEmulators } from './firebase';
import { idToEmail, idToPassword } from './ids';
import type { AuditAction, Profile, Role } from './types';

// הפעולות של הקב"ט על משתמשים. רצות באפליקציה עצמה (בלי Cloud Functions, כדי להישאר בתוכנית החינמית).
// מה שמותר נאכף ב-firestore.rules: רק קב"ט פעיל כותב ל-users / userPrivate / audit.

/** שגיאה עם הודעה בעברית שאפשר להציג כמו שהיא. */
export class AppError extends Error {}

function requireOnline() {
  if (!navigator.onLine) throw new AppError('אין חיבור לרשת. נסו שוב כשיש קליטה.');
}

function audit(batch: WriteBatch, actor: Profile, action: AuditAction, targetUid: string, targetName: string) {
  batch.set(doc(collection(db, 'audit')), {
    action,
    actorUid: actor.uid,
    actorName: actor.name,
    targetUid,
    targetName,
    at: serverTimestamp(),
  });
}

/**
 * חשבון הכניסה לת.ז. נוצר דרך מופע Firebase נפרד, כדי שהקב"ט עצמו יישאר מחובר.
 * אם כבר יש חשבון (רישום קודם שנקטע, או חשבון שנוצר מבחוץ עם אותה סיסמה) – משתמשים בו.
 */
async function authAccountFor(idNumber: string): Promise<string> {
  const helper = initializeApp(firebaseConfig, `create-user-${Date.now()}`);
  try {
    const helperAuth = initializeAuth(helper, { persistence: inMemoryPersistence });
    if (useEmulators) connectAuthEmulator(helperAuth, AUTH_EMULATOR, { disableWarnings: true });
    const email = idToEmail(idNumber);
    const password = idToPassword(idNumber);
    try {
      return (await createUserWithEmailAndPassword(helperAuth, email, password)).user.uid;
    } catch (e) {
      if ((e as { code?: string }).code !== 'auth/email-already-in-use') throw e;
    }
    try {
      return (await signInWithEmailAndPassword(helperAuth, email, password)).user.uid;
    } catch {
      throw new AppError('כבר קיים חשבון כניסה לתעודת הזהות הזו, ואי אפשר להשתמש בו. פנו למי שמתחזק את המערכת.');
    }
  } finally {
    await deleteApp(helper).catch(() => {});
  }
}

/** הקב"ט רושם משתמש חדש. מרגע זה הוא נכנס עם הת.ז. */
export async function createUser(actor: Profile, u: { name: string; idNumber: string; phone: string; role: Role }) {
  requireOnline();
  const uid = await authAccountFor(u.idNumber);
  if ((await getDoc(doc(db, 'users', uid))).exists()) {
    throw new AppError('כבר רשום משתמש עם תעודת הזהות הזו.');
  }
  const batch = writeBatch(db);
  batch.set(doc(db, 'users', uid), {
    name: u.name,
    role: u.role,
    active: true,
    createdAt: serverTimestamp(),
    createdBy: actor.uid,
  });
  batch.set(doc(db, 'userPrivate', uid), { idNumber: u.idNumber, phone: u.phone });
  audit(batch, actor, 'user.create', uid, u.name);
  await batch.commit();
}

/** phone: undefined – בלי שינוי; '' – מחיקה. */
export async function updateUser(actor: Profile, target: Profile, u: { name: string; role: Role; phone?: string }) {
  requireOnline();
  if (target.uid === actor.uid && u.role !== target.role) throw new AppError('אי אפשר לשנות את התפקיד של עצמך.');
  const batch = writeBatch(db);
  batch.update(doc(db, 'users', target.uid), { name: u.name, role: u.role });
  if (u.phone !== undefined) {
    batch.set(doc(db, 'userPrivate', target.uid), { phone: u.phone === '' ? deleteField() : u.phone }, { merge: true });
  }
  audit(batch, actor, 'user.update', target.uid, u.name);
  await batch.commit();
}

/** השבתה חוסמת מיד: ה-Rules בודקים active בכל קריאה, והאפליקציה של המשתמש מתנתקת. */
export async function setUserActive(actor: Profile, target: Profile, active: boolean) {
  requireOnline();
  if (target.uid === actor.uid) throw new AppError('אי אפשר להשבית את עצמך.');
  const batch = writeBatch(db);
  batch.update(doc(db, 'users', target.uid), { active });
  audit(batch, actor, active ? 'user.activate' : 'user.deactivate', target.uid, target.name);
  await batch.commit();
}

/** הודעת שגיאה בעברית מתוך שגיאה של Firebase. */
export function errorMessage(e: unknown): string {
  if (e instanceof AppError) return e.message;
  const code = (e as { code?: string }).code ?? '';
  if (code.endsWith('unavailable') || code === 'auth/network-request-failed') {
    return 'אין חיבור לרשת. נסו שוב כשיש קליטה.';
  }
  if (code === 'permission-denied') return 'אין הרשאה לפעולה הזו.';
  return 'משהו השתבש. נסו שוב.';
}
