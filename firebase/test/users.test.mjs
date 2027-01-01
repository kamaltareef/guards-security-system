import test from 'node:test';
import { collection, deleteDoc, deleteField, doc, getDoc, getDocs, limit, orderBy, query, setDoc, updateDoc } from 'firebase/firestore';
import { denied, GUARD, GUARD2, INACTIVE, NAMES, now, OFFICER, ok, setup } from './helpers.mjs';

const t = setup('users');
const audit = (over = {}) => ({ action: 'user.create', actorUid: OFFICER, actorName: NAMES[OFFICER], targetUid: 'new1', targetName: 'חדש', at: now(), ...over });
const user = (over = {}) => ({ name: 'חדש', role: 'guard', active: true, createdAt: now(), createdBy: OFFICER, ...over });
const secret = (over = {}) => ({ idNumber: '000000059', phone: '0500000009', ...over });
const create = (uid, u = user(), p = secret(), a = audit()) => t.batch(uid, [['users/new1', u], ['userPrivate/new1', p], ['audit/a1', a]]);

test('everyone reads their own profile, also when inactive', async () => {
  for (const uid of [OFFICER, GUARD, INACTIVE]) await ok(getDoc(doc(t.as(uid), `users/${uid}`)));
  await denied(getDoc(doc(t.as(GUARD), `users/${GUARD2}`)));
  await denied(getDoc(doc(t.as(null), `users/${GUARD}`)));
});

test('only the officer lists users, private data and audit', async () => {
  for (const [uid, expect] of [[OFFICER, ok], [GUARD, denied], [INACTIVE, denied], [null, denied]]) {
    const db = t.as(uid);
    await expect(getDocs(query(collection(db, 'users'), orderBy('name'))));
    await expect(getDoc(doc(db, `userPrivate/${GUARD}`)));
    await expect(getDocs(query(collection(db, 'audit'), orderBy('at', 'desc'), limit(20))));
  }
});

test('the officer registers a user, with private data and audit', () => ok(create(OFFICER)));
test('a guard or an inactive user does not register', async () => {
  await denied(create(GUARD, user({ createdBy: GUARD }), secret(), audit({ actorUid: GUARD, actorName: NAMES[GUARD] })));
  await denied(create(INACTIVE, user({ createdBy: INACTIVE }), secret(), audit({ actorUid: INACTIVE, actorName: NAMES[INACTIVE] })));
});
test('registration is refused on bad fields', async () => {
  await denied(setDoc(doc(t.as(OFFICER), 'users/new1'), user())); // בלי userPrivate
  await denied(create(OFFICER, user({ name: 'א' })));
  await denied(create(OFFICER, user({ role: 'admin' })));
  await denied(create(OFFICER, user({ active: false })));
  await denied(create(OFFICER, user({ extra: 1 })));
  await denied(create(OFFICER, user(), secret({ idNumber: '123' })));
  await denied(create(OFFICER, user(), secret({ phone: '123' })));
  await denied(create(OFFICER, user(), secret(), audit({ action: 'other' })));
  await denied(create(OFFICER, user(), secret(), audit({ actorName: 'אחר' })));
});

test('the officer edits and deactivates others, not their own role', async () => {
  const db = t.as(OFFICER);
  await ok(updateDoc(doc(db, `users/${GUARD}`), { name: 'שם חדש', role: 'officer' }));
  await ok(updateDoc(doc(db, `users/${GUARD2}`), { active: false }));
  await ok(updateDoc(doc(db, `users/${OFFICER}`), { name: 'שם חדש' }));
  await denied(updateDoc(doc(db, `users/${OFFICER}`), { role: 'guard' }));
  await denied(updateDoc(doc(db, `users/${OFFICER}`), { active: false }));
  await denied(updateDoc(doc(t.as(GUARD2), `users/${GUARD2}`), { active: true }));
  await denied(deleteDoc(doc(db, `users/${GUARD}`)));
});

test('the phone changes or is removed; the id number never changes', async () => {
  await t.seed({ [`userPrivate/${GUARD}`]: secret() });
  const ref = doc(t.as(OFFICER), `userPrivate/${GUARD}`);
  await ok(setDoc(ref, { phone: '0500000008' }, { merge: true }));
  await ok(setDoc(ref, { phone: deleteField() }, { merge: true }));
  await denied(updateDoc(ref, { idNumber: '000000067' }));
});

test('audit is written once', async () => {
  await t.seed({ 'audit/a1': audit() });
  await denied(updateDoc(doc(t.as(OFFICER), 'audit/a1'), { targetName: 'x' }));
  await denied(deleteDoc(doc(t.as(OFFICER), 'audit/a1')));
});

test('a collection that is not listed is closed to everyone', async () => {
  await denied(getDoc(doc(t.as(OFFICER), 'other/x')));
  await denied(setDoc(doc(t.as(OFFICER), 'other/x'), { a: 1 }));
});
