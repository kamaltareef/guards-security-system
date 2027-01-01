// כלים לבדיקות הכללים. כל קובץ בדיקות רץ בפרויקט דמה משלו, ולכן הקבצים רצים
// במקביל על אותו אמולטור בלי להפריע זה לזה.
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Bytes, doc, serverTimestamp, setDoc, setLogLevel, Timestamp, writeBatch } from 'firebase/firestore';

setLogLevel('silent'); // דחייה צפויה נרשמת כאזהרה.

export const now = serverTimestamp;
export const ok = assertSucceeds;
export const denied = assertFails;
export const SHIFT = '2027-01-01';
export const OFFICER = 'officer1';
export const GUARD = 'guard1';
export const GUARD2 = 'guard2';
export const INACTIVE = 'inactive1';
export const NAMES = { [OFFICER]: 'קב"ט לדוגמה', [GUARD]: 'שומר לדוגמה', [GUARD2]: 'שומר שני', [INACTIVE]: 'לא פעיל' };

export const hash = (code) => createHash('sha256').update(code, 'utf8').digest('hex');
/** מזהה של 20 תווים, כמו של Firestore. */
export const id20 = (c) => c.repeat(20);
export const minutesAgo = (m) => Timestamp.fromMillis(Date.now() - m * 60_000);

/** מאתחל את הסביבה. `RULES` מאפשר להריץ את אותן בדיקות על עותק אחר. */
export function setup(name) {
  const ctx = {};
  before(async () => {
    ctx.env = await initializeTestEnvironment({
      projectId: `demo-${name}`,
      firestore: { rules: readFileSync(process.env.RULES ?? new URL('../../firestore.rules', import.meta.url), 'utf8') },
    });
  });
  beforeEach(async () => {
    await ctx.env.clearFirestore();
    await ctx.seed({
      [`users/${OFFICER}`]: { name: NAMES[OFFICER], role: 'officer', active: true },
      [`users/${GUARD}`]: { name: NAMES[GUARD], role: 'guard', active: true },
      [`users/${GUARD2}`]: { name: NAMES[GUARD2], role: 'guard', active: true },
      [`users/${INACTIVE}`]: { name: NAMES[INACTIVE], role: 'guard', active: false },
    });
  });
  after(() => ctx.env?.cleanup());
  /** כותב בלי הכללים. */
  ctx.seed = (docs) => ctx.env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await Promise.all(Object.entries(docs).map(([p, d]) => setDoc(doc(db, p), d)));
  });
  /** Firestore של המשתמש, או `null` למי שלא מחובר. */
  ctx.as = (uid) => (uid ? ctx.env.authenticatedContext(uid) : ctx.env.unauthenticatedContext()).firestore();
  /** batch: כל שורה היא [נתיב, נתונים] ל-set, או [נתיב, נתונים, 'update']. */
  ctx.batch = (uid, writes) => {
    const db = ctx.as(uid);
    const b = writeBatch(db);
    for (const [p, d, op] of writes) op === 'update' ? b.update(doc(db, p), d) : b.set(doc(db, p), d);
    return b.commit();
  };
  return ctx;
}

export const report = (over = {}) => ({
  type: 'incident', guardUid: GUARD, guardName: NAMES[GUARD], note: 'הערה', alarm: null, alarmMode: null,
  photos: [], shift: SHIFT, clientTime: Timestamp.now(), createdAt: now(), ...over,
});
export const photoRef = (id, n) => ({ path: `reportPhotos/${id}-${n}`, w: 10, h: 10 });
export const photo = (id, uid = GUARD, size = 1000) => ({ reportId: id, guardUid: uid, data: Bytes.fromUint8Array(new Uint8Array(size)) });
export const check = (over = {}) => ({
  shift: SHIFT, itemId: 'patrol', title: 'סיור', guardUid: GUARD, guardName: NAMES[GUARD],
  clientTime: Timestamp.now(), at: now(), ...over,
});
