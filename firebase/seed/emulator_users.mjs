// משתמשי הבדיקה באמולטור המקומי: אותם אנשים ואותם מזהים כמו ב-`mockUsers`
// (`lib/data/mock/mock_backend.dart`). הנתונים מומצאים וכבר ציבוריים, ולכן הם
// לאמולטור בלבד. הכתובות קבועות כאן, ואי אפשר להפנות את הסקריפט לפרויקט אמיתי.
// הרצה חוזרת מחזירה את המשתמשים האלה למצב ההתחלתי.
process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';

const { initializeApp } = await import('firebase-admin/app');
const { getAuth } = await import('firebase-admin/auth');
const { FieldValue, getFirestore } = await import('firebase-admin/firestore');

const users = [
  { uid: 'u-officer', id: '000000018', phone: '0500000001', name: 'קב"ט לדוגמה', role: 'officer', active: true },
  { uid: 'u-guard', id: '000000026', phone: '0500000002', name: 'שומר לדוגמה', role: 'guard', active: true },
  { uid: 'u-guard2', id: '000000067', phone: '0500000003', name: 'שומר שני', role: 'guard', active: true },
  { uid: 'u-inactive', id: '000000034', name: 'שומר לא פעיל', role: 'guard', active: false },
];

const app = initializeApp({ projectId: 'demo-nightguard' });
const auth = getAuth(app);
const db = getFirestore(app);

for (const u of users) {
  // `idToEmail` ו-`idToPassword` ב-`lib/core/ids.dart`.
  const login = { email: `${u.id}@guards.invalid`, password: `pkh-${u.id}` };
  await auth.updateUser(u.uid, login).catch((e) => {
    if (e.code !== 'auth/user-not-found') throw e;
    return auth.createUser({ uid: u.uid, ...login });
  });
  const batch = db.batch();
  batch.set(db.doc(`users/${u.uid}`), {
    name: u.name, role: u.role, active: u.active, createdAt: FieldValue.serverTimestamp(), createdBy: 'u-officer',
  });
  batch.set(db.doc(`userPrivate/${u.uid}`), { idNumber: u.id, ...(u.phone && { phone: u.phone }) });
  await batch.commit();
}
console.log(`${users.length} users in the emulator (demo-nightguard).`);
