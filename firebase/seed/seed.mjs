// נתוני ההתחלה (FR-54.19, FR-54.20). כברירת מחדל האמולטור המקומי. שום דבר קיים
// לא נדרס: האתר נטען פעם אחת ב-batch אחד, ומשתמש שכבר קיים נשאר כמו שהוא.
//
//   npm run seed                                האמולטור
//   node seed/seed.mjs --project <ID>           הפרויקט האמיתי: רק מציג מה ייכתב
//   node seed/seed.mjs --project <ID> --write   כותב
//
// לפרויקט האמיתי GOOGLE_APPLICATION_CREDENTIALS מצביע על מפתח שירות מחוץ
// לתיקיית הפרויקט. את הקב"ט הראשון מקימים קודם באפליקציה (S-32).
import { createHash, randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { isAbsolute, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const { values: args } = parseArgs({ options: { project: { type: 'string' }, write: { type: 'boolean', default: false } } });
const projectId = args.project ?? 'demo-nightguard';
const demo = projectId.startsWith('demo-');
const write = demo || args.write;
const root = resolve(fileURLToPath(new URL('../..', import.meta.url)));

if (demo) {
  process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
  process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
} else {
  delete process.env.FIRESTORE_EMULATOR_HOST;
  delete process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const key = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!key) fail('חסר GOOGLE_APPLICATION_CREDENTIALS: הנתיב של מפתח השירות.');
  const inside = relative(root, resolve(key));
  if (!inside.startsWith('..') && !isAbsolute(inside)) fail('מפתח השירות חייב להיות מחוץ לתיקיית הפרויקט: המאגר ציבורי.');
  const owner = JSON.parse(readFileSync(key, 'utf8')).project_id;
  if (owner !== projectId) fail(`המפתח שייך לפרויקט ${owner}, ולא ל-${projectId}.`);
}

const { applicationDefault, initializeApp } = await import('firebase-admin/app');
const { getAuth } = await import('firebase-admin/auth');
const { FieldValue, getFirestore } = await import('firebase-admin/firestore');
const app = initializeApp({ projectId, ...(!demo && { credential: applicationDefault() }) });
const auth = getAuth(app);
const db = getFirestore(app);
const now = FieldValue.serverTimestamp();

console.log(`פרויקט: ${projectId}${demo ? ' (אמולטור)' : write ? '' : ' (תצוגה בלבד, בלי כתיבה)'}`);
const officer = await seedUsers();
await seedSite(officer);
if (!write) console.log('לא נכתב כלום. לכתיבה מוסיפים --write.');

function fail(message) {
  console.error(message);
  process.exit(1);
}

/** קוד חדש בפורמט של האפליקציה (`newCheckpointCode`): `NG1:` ועוד 20 תווים. */
function randomCode() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  let code = '';
  // 248 = 4 × 62: בלי ערכים שמטים את ההתפלגות.
  while (code.length < 20) for (const b of randomBytes(32)) if (b < 248 && code.length < 20) code += chars[b % 62];
  return `NG1:${code}`;
}

/** האתר כולו ב-batch אחד. אם `maps/site` קיים, הכול כבר נטען. */
async function seedSite(by) {
  if ((await db.doc('maps/site').get()).exists) return console.log('האתר: כבר קיים, בלי שינוי.');
  const seed = JSON.parse(readFileSync(new URL('site_data.json', import.meta.url), 'utf8'));
  const batch = db.batch();
  const counts = {};
  const add = (path, data) => {
    const collection = path.split('/')[0];
    counts[collection] = (counts[collection] ?? 0) + 1;
    batch.create(db.doc(path), data);
  };
  for (const [path, data] of Object.entries(seed.docs)) add(path, data);
  add('mapImages/site', { data: readFileSync(resolve(root, seed.image)) });
  const stamp = { updatedBy: by, updatedAt: now };
  const addCode = (collection, id, data, demoCode) => {
    const code = demo ? demoCode : randomCode();
    add(`${collection}s/${id}`, { ...data, codeHash: createHash('sha256').update(code, 'utf8').digest('hex'), ...stamp });
    add(`${collection}Codes/${id}`, { code });
  };
  for (const c of seed.checkpoints) addCode('checkpoint', c.id, { pointId: c.id, name: c.name, active: true }, c.demoCode);
  for (const [kind, demoCode] of Object.entries(seed.markers)) addCode('patrolMarker', kind, { kind }, demoCode);
  if (write) await batch.commit();
  console.log(`האתר: ${Object.entries(counts).map(([k, n]) => `${k} ${n}`).join(', ')}.`);
}

/** באמולטור משתמשי הבדיקה וקוד ההקמה. בפרויקט האמיתי רק מוצא את הקב"ט. מחזיר את ה-uid שלו. */
async function seedUsers() {
  if (demo) {
    // אותם אנשים ומזהים כמו ב-`mockUsers` (`lib/data/mock/mock_backend.dart`).
    const users = [
      { uid: 'u-officer', id: '000000018', phone: '0500000001', name: 'קב"ט לדוגמה', role: 'officer', active: true },
      { uid: 'u-guard', id: '000000026', phone: '0500000002', name: 'שומר לדוגמה', role: 'guard', active: true },
      { uid: 'u-guard2', id: '000000067', phone: '0500000003', name: 'שומר שני', role: 'guard', active: true },
      { uid: 'u-inactive', id: '000000034', name: 'שומר לא פעיל', role: 'guard', active: false },
    ];
    let created = 0;
    for (const u of users) if (await addUser(u, 'u-officer')) created++;
    console.log(`משתמשים: ${created} חדשים, ${users.length - created} כבר קיימים.`);
    // `mockSetupCode`. קוד שכבר נוצל לא מתחדש: מוחקים את המסמך וטוענים שוב.
    const code = db.doc('setup/officer');
    if (!(await code.get()).exists) await code.create({ code: 'TEST-TEST-TEST-TEST' });
    return 'u-officer';
  }
  const found = await db.collection('users').where('role', '==', 'officer').where('active', '==', true).limit(1).get();
  if (!found.empty) {
    console.log('קב"ט: קיים.');
    return found.docs[0].id;
  }
  fail('אין קב"ט פעיל. קודם מקימים אותו באפליקציה: "הקמת האתר" במסך הכניסה.');
}

/** חשבון כניסה ומסמכי המשתמש. לא משנה משתמש קיים. `true` אם נוצר. */
async function addUser(u, createdBy) {
  // `idToEmail` ו-`idToPassword` ב-`lib/core/ids.dart`.
  const account = { uid: u.uid, email: `${u.id}@guards.invalid`, password: `pkh-${u.id}` };
  await auth.createUser(account).catch((e) => {
    if (!demo || !['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e;
  });
  if ((await db.doc(`users/${u.uid}`).get()).exists) return false;
  const batch = db.batch();
  batch.create(db.doc(`users/${u.uid}`), { name: u.name, role: u.role, active: u.active, createdAt: now, createdBy });
  batch.create(db.doc(`userPrivate/${u.uid}`), { idNumber: u.id, ...(u.phone && { phone: u.phone }) });
  await batch.commit();
  return true;
}
