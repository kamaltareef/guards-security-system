// הקמת הקב"ט הראשון ושחזור גישה, עם קוד חד-פעמי (FR-54.21 – FR-54.26).
import test from 'node:test';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import { denied, GUARD, INACTIVE, NAMES, now, OFFICER, ok, setup } from './helpers.mjs';

const t = setup('setup');
const CODE = 'ABCD-EFGH-2345-6789';
const NEW = 'new1';
const NAME = 'קב"ט חדש';

const issue = (data = { code: CODE }) => t.seed({ 'setup/officer': data });
const use = (uid, over = {}) => ['setup/officer', { entered: CODE, usedBy: uid, usedAt: now(), ...over }, 'update'];
const user = (uid, over = {}) => [`users/${uid}`, { name: NAME, role: 'officer', active: true, createdAt: now(), createdBy: uid, ...over }];
const secret = (uid, over = {}) => [`userPrivate/${uid}`, { idNumber: '000000059', phone: '0500000009', ...over }];
const audit = (uid, over = {}) => [`audit/a-${uid}`, { action: 'user.create', actorUid: uid, actorName: NAME, targetUid: uid, targetName: NAME, at: now(), ...over }];
const first = (uid = NEW) => [use(uid), user(uid), secret(uid), audit(uid)];
const promote = (uid, over = {}) => [`users/${uid}`, { role: 'officer', active: true, ...over }, 'update'];
const recover = (uid) => [use(uid), promote(uid), audit(uid, { action: 'user.update', actorName: NAMES[uid], targetName: NAMES[uid] })];

test('the first officer: a valid code, and then a real officer', async () => {
  await issue();
  await ok(t.batch(NEW, first()));
  await ok(getDocs(collection(t.as(NEW), 'users')));
});

test('recovery: a guard, also an inactive one, becomes an active officer', async () => {
  for (const uid of [GUARD, INACTIVE]) {
    await issue();
    await ok(t.batch(uid, recover(uid)));
    await ok(getDocs(collection(t.as(uid), 'users')));
  }
});

test('no code, a wrong, missing, short or used code', async () => {
  await denied(t.batch(NEW, first())); // אין מסמך
  await issue();
  await denied(t.batch(NEW, first().slice(1)));
  const [, ...rest] = first();
  await denied(t.batch(NEW, [use(NEW, { entered: 'ABCD-EFGH-2345-6788' }), ...rest]));
  await denied(t.batch(NEW, [['setup/officer', { usedBy: NEW, usedAt: now() }, 'update'], ...rest])); // בלי להקליד קוד
  for (const code of ['1234', '', 'abcd-efgh-2345-6789', 1234]) {
    await issue({ code });
    await denied(t.batch(NEW, [use(NEW, { entered: code }), ...rest]));
  }
  await issue({ code: CODE, usedBy: OFFICER });
  await denied(t.batch(NEW, first()));
});

test('one code makes one officer, and only once', async () => {
  await issue();
  await ok(t.batch(NEW, first()));
  await denied(t.batch('new2', first('new2')));
  await denied(t.batch(GUARD, recover(GUARD)));
  // קב"ט שהושבת לא מפעיל את עצמו בקוד שכבר ניצל.
  await t.env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `users/${NEW}`), { active: false }));
  await denied(t.batch(NEW, [promote(NEW)]));
  await denied(t.batch(NEW, [use(NEW), promote(NEW)]));
});

test('only for oneself, and only when signed in', async () => {
  await issue();
  await denied(t.batch(null, first()));
  await denied(t.batch(NEW, [use(NEW), user('new2', { createdBy: NEW }), secret('new2'), audit(NEW)]));
  await denied(t.batch(NEW, [use(NEW), user(NEW), secret(NEW), promote(GUARD)]));
  await denied(t.batch(NEW, [use('new2'), ...first().slice(1)]));
  await denied(t.batch(NEW, [use(NEW), user(NEW), secret(NEW), audit(NEW, { actorUid: OFFICER })]));
  await denied(t.batch(NEW, [use(NEW), user(NEW), secret(NEW), audit(NEW, { actorName: 'אחר', targetName: 'אחר' })]));
});

test('everything together or nothing, with valid fields', async () => {
  await issue();
  await denied(t.batch(NEW, [use(NEW)])); // ניצול בלי משתמש
  await denied(t.batch(NEW, [use(NEW), user(NEW), audit(NEW)])); // בלי userPrivate
  await denied(t.batch(NEW, [use(NEW), user(NEW, { role: 'guard' }), secret(NEW)]));
  await denied(t.batch(NEW, [use(NEW), user(NEW, { active: false }), secret(NEW)]));
  await denied(t.batch(NEW, [use(NEW), user(NEW, { name: 'א' }), secret(NEW)]));
  await denied(t.batch(NEW, [use(NEW), user(NEW), secret(NEW, { idNumber: '123' })]));
  await denied(t.batch(NEW, [use(NEW, { code: 'ZZZZ-ZZZZ-ZZZZ-ZZZZ' }), user(NEW), secret(NEW)]));
  await denied(t.batch(GUARD, [use(GUARD), promote(GUARD, { name: 'שם אחר' })]));
  await ok(t.batch(NEW, first())); // אף ניסיון כזה לא ניצל את הקוד
});

test('without using the code a guard cannot change their own role', async () => {
  await issue();
  await denied(t.batch(GUARD, [promote(GUARD)]));
  await denied(t.batch(INACTIVE, [[`users/${INACTIVE}`, { active: true }, 'update']]));
});

test('nobody reads, creates or deletes the code', async () => {
  await issue();
  for (const uid of [OFFICER, GUARD, NEW, null]) {
    const ref = doc(t.as(uid), 'setup/officer');
    await denied(getDoc(ref));
    await denied(deleteDoc(ref));
    await denied(getDocs(collection(t.as(uid), 'setup')));
    await denied(setDoc(doc(t.as(uid), 'setup/other'), { code: CODE }));
  }
  await t.env.clearFirestore();
  await denied(setDoc(doc(t.as(OFFICER), 'setup/officer'), { code: CODE }));
});
