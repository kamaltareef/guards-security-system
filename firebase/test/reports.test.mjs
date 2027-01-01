import test from 'node:test';
import { collection, deleteDoc, doc, getDoc, getDocs, orderBy, query, setDoc, Timestamp, updateDoc, where } from 'firebase/firestore';
import { denied, GUARD, GUARD2, id20, INACTIVE, minutesAgo, NAMES, now, OFFICER, ok, photo, photoRef, report, setup } from './helpers.mjs';

const t = setup('reports');
const ID = id20('R');
const PATH = `reports/${ID}`;

/** דיווח שכבר בשרת, ו-batch של התיקון שלו. */
async function seeded(over = {}) {
  const r = report({ createdAt: minutesAgo(30), ...over });
  await t.seed({ [PATH]: r });
  return r;
}
const version = (r, over = {}) => ({
  note: r.note, alarm: r.alarm, alarmMode: r.alarmMode, photos: r.photos, by: r.guardUid, byName: r.guardName, at: r.createdAt, ...over,
});
const edit = (uid, over = {}) => ({ note: 'תוקן', version: 2, editedBy: uid, editedByName: NAMES[uid], editedAt: now(), editReason: 'טעות', ...over });
const correct = (uid, r, e = {}, v = {}) => t.batch(uid, [[`${PATH}/versions/1`, version(r, v)], [PATH, edit(uid, e), 'update']]);

test('the log is shared by active users, one week by shift', async () => {
  await seeded();
  const week = (uid) => getDocs(query(collection(t.as(uid), 'reports'), where('shift', '>=', '2026-12-27'), where('shift', '<=', '2027-01-02'), orderBy('shift')));
  await ok(week(GUARD2));
  await denied(week(INACTIVE));
  await denied(week(null));
});

test('each report type accepts what the form sends', async () => {
  const p = [photoRef(ID, 1)];
  for (const r of [
    {}, { type: 'problem' }, { type: 'open', alarm: false, photos: p, note: '' },
    { type: 'close', alarm: false, photos: p, note: '' }, { type: 'close', alarm: true, alarmMode: 'house1', photos: p, note: '' },
  ]) {
    await ok(setDoc(doc(t.as(GUARD), PATH), report(r)));
    await t.env.clearFirestore();
    await t.seed({ [`users/${GUARD}`]: { name: NAMES[GUARD], role: 'guard', active: true } });
  }
});

test('a report is refused on bad fields', async () => {
  const p = [photoRef(ID, 1)];
  for (const bad of [
    { guardUid: GUARD2 }, { guardName: 'אחר' }, { note: ' ' }, { note: 'x'.repeat(2001) }, { type: 'other' }, { shift: 'x' },
    { createdAt: Timestamp.now() }, { clientTime: Timestamp.fromMillis(Date.now() + 10 * 60_000) }, { extra: 1 }, { photos: Array(21).fill(p[0]) },
    { type: 'close', alarm: true, alarmMode: 'full' }, { type: 'close', alarm: true, photos: p }, { type: 'open', alarm: true, alarmMode: 'full', photos: p },
    { type: 'patrol', note: '' }, { patrolId: 'p1' },
  ]) await denied(setDoc(doc(t.as(GUARD), PATH), report(bad)));
  await denied(setDoc(doc(t.as(INACTIVE), PATH), report({ guardUid: INACTIVE, guardName: NAMES[INACTIVE] })));
});

test('a report that is sent again is refused, and is never deleted', async () => {
  await ok(setDoc(doc(t.as(GUARD), PATH), report()));
  await denied(setDoc(doc(t.as(GUARD), PATH), report()));
  await denied(deleteDoc(doc(t.as(OFFICER), PATH)));
});

test('photos: before the report is sent, in your own name, under 1MB', async () => {
  const ref = (uid, n = 1) => doc(t.as(uid), `reportPhotos/${ID}-${n}`);
  await ok(setDoc(ref(GUARD), photo(ID, GUARD, 999_999)));
  await ok(setDoc(ref(GUARD), photo(ID))); // ניסיון חוזר
  await denied(setDoc(ref(GUARD2), photo(ID, GUARD2))); // של שומר אחר
  await denied(setDoc(ref(GUARD, 2), photo(ID, GUARD, 1_000_000)));
  await denied(setDoc(ref(GUARD, 2), photo(ID, GUARD2)));
  await denied(setDoc(doc(t.as(GUARD), 'reportPhotos/x-1'), photo('x')));
  await ok(setDoc(doc(t.as(GUARD), PATH), report({ photos: [photoRef(ID, 1)] })));
  await denied(setDoc(ref(GUARD), photo(ID))); // נעולה אחרי השליחה
  await ok(getDoc(ref(GUARD2)));
  await denied(getDoc(ref(INACTIVE)));
  await denied(deleteDoc(ref(OFFICER)));
});

test('a new photo of an existing report: only who may correct it', async () => {
  await seeded({ photos: [photoRef(ID, 1)] });
  await denied(setDoc(doc(t.as(GUARD2), `reportPhotos/${ID}-2`), photo(ID, GUARD2)));
  await ok(setDoc(doc(t.as(GUARD), `reportPhotos/${ID}-2`), photo(ID)));
  await ok(setDoc(doc(t.as(OFFICER), `reportPhotos/${ID}-3`), photo(ID, OFFICER)));
});

test('the guard corrects a report WITHOUT photos', async () => ok(correct(GUARD, await seeded())));
test('the officer corrects any report, and adds a first photo', async () =>
  ok(correct(OFFICER, await seeded(), { photos: [photoRef(ID, 1)] })));
test('a correction of a report with photos keeps them and may add', async () =>
  ok(correct(GUARD, await seeded({ photos: [photoRef(ID, 1)] }), { photos: [photoRef(ID, 1), photoRef(ID, 2)] })));

test('a correction never removes, replaces or reorders photos', async () => {
  const [a, b, c] = [1, 2, 3].map((n) => photoRef(ID, n));
  const r = await seeded({ photos: [a, b] });
  for (const photos of [[], [a], [a, c], [b, a], [c, a, b]]) await denied(correct(OFFICER, r, { photos }));
});

test('a correction by another guard, or after 16 hours, is refused', async () => {
  const r = await seeded();
  await denied(correct(GUARD2, r));
  await denied(correct(INACTIVE, r));
  const old = await seeded({ createdAt: minutesAgo(16 * 60 + 1) });
  await denied(correct(GUARD, old));
  await ok(correct(OFFICER, old));
});

test('a correction is refused on bad fields, or without the version', async () => {
  const r = await seeded();
  for (const e of [{ version: 3 }, { editedByName: 'אחר' }, { editedAt: Timestamp.now() }, { editReason: '' }, { editReason: 'x'.repeat(201) }, { note: ' ' }, { guardName: 'x' }, { type: 'problem' }, { shift: '2027-01-02' }]) {
    await denied(correct(GUARD, r, e));
  }
  for (const v of [{ note: 'שקר' }, { by: GUARD2 }, { at: Timestamp.now() }, { reason: 'x' }]) await denied(correct(GUARD, r, {}, v));
  await denied(updateDoc(doc(t.as(GUARD), PATH), edit(GUARD)));
  await denied(setDoc(doc(t.as(GUARD), `${PATH}/versions/1`), version(r)));
});

test('a second correction; the loser of a conflict is refused; versions are final', async () => {
  const r = await seeded();
  await ok(correct(OFFICER, r));
  await denied(correct(GUARD, r)); // התנגשות: עוד על גרסה 1
  const cur = (await getDoc(doc(t.as(GUARD), PATH))).data();
  await ok(t.batch(GUARD, [
    [`${PATH}/versions/2`, { note: cur.note, alarm: null, alarmMode: null, photos: [], by: OFFICER, byName: NAMES[OFFICER], at: cur.editedAt, reason: cur.editReason }],
    [PATH, edit(GUARD, { note: 'שוב', version: 3 }), 'update'],
  ]));
  await ok(getDocs(collection(t.as(GUARD2), `${PATH}/versions`)));
  await denied(getDocs(collection(t.as(INACTIVE), `${PATH}/versions`)));
  await denied(updateDoc(doc(t.as(OFFICER), `${PATH}/versions/1`), { note: 'x' }));
  await denied(deleteDoc(doc(t.as(OFFICER), `${PATH}/versions/1`)));
});
