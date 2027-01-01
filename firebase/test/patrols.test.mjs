import test from 'node:test';
import { collection, deleteDoc, doc, getDoc, getDocs, onSnapshot, setDoc, Timestamp, updateDoc } from 'firebase/firestore';
import { check, denied, GUARD, GUARD2, hash, id20, INACTIVE, NAMES, now, OFFICER, ok, report, SHIFT, setup } from './helpers.mjs';

const t = setup('patrols');
const PID = id20('P');
const RID = id20('R');
const PATH = `patrols/${PID}`;
const ids = (n) => Array.from({ length: n }, (_, i) => `point-${i}`);
const T0 = Timestamp.fromMillis(1_798_750_000_000);
const scan = (id, over = {}) => ({ checkpointId: id, name: id, t: T0, method: 'qr', ...over });
const scans = (list) => ({ scans: list.map((i) => scan(i)), scannedIds: list });
const start = (over = {}) => ({
  guardUid: GUARD, guardName: NAMES[GUARD], shift: SHIFT, clientStart: Timestamp.now(), startedAt: now(), status: 'active',
  route: false, expected: ids(6), scannedIds: [], scans: [], itemId: 'patrol', ...over,
});
const begin = (over) => setDoc(doc(t.as(GUARD), PATH), start(over));
const record = (data, uid = GUARD) => updateDoc(doc(t.as(uid), PATH), data);
const done = (list, over = {}) => ({ status: 'done', ...scans(list), points: [], distanceM: 0, clientEnd: Timestamp.now(), endedAt: now(), reportId: RID, ...over });
const patrolReport = (over = {}) => report({ type: 'patrol', note: '', patrolId: PID, ...over });
const finish = (list, { d = {}, r = {}, uid = GUARD } = {}) => t.batch(uid, [
  [PATH, done(list, d), 'update'], [`reports/${RID}`, patrolReport(r)], ['checks/c1', check({ reportId: RID })],
]);

test('a whole patrol: start, one scan at a time, finish with report and check', async () => {
  await ok(begin());
  for (let n = 1; n <= 6; n++) await ok(record(scans(ids(n))));
  await ok(finish(ids(6)));
});
test('scans in any order', async () => {
  await ok(begin());
  await ok(record(scans(['point-4'])));
  await ok(record(scans(['point-4', 'point-0'])));
});
// 13 כמו באתר, ו-100 הוא הגבול (maxScans).
for (const n of [13, 100]) {
  test(`a patrol of ${n} points, all at once after an offline patrol`, async () => {
    await ok(begin({ expected: ids(n) }));
    await ok(finish(ids(n)));
  });
}

test('a patrol is not finished without all the points or without its report', async () => {
  await ok(begin());
  await denied(finish(ids(5)));
  await denied(record(done(ids(6))));
  await denied(finish(ids(6), { r: { patrolId: id20('X') } }));
  await denied(finish(ids(6), { d: { points: [{ x: 1, y: 1, t: T0 }] } })); // בלי מסלול
  await denied(setDoc(doc(t.as(GUARD), `reports/${RID}`), patrolReport()));
});

test('recorded scans stay; only expected points, each once', async () => {
  await ok(begin());
  await ok(record(scans(ids(2))));
  await denied(record(scans([])));
  await denied(record(scans(ids(1))));
  await denied(record(scans(['point-1', 'point-0'])));
  await denied(record({ scans: [scan('point-0', { t: Timestamp.now() }), scan('point-1')], scannedIds: ids(2) }));
  await denied(record(scans([...ids(2), 'point-0'])));
  await denied(record(scans([...ids(2), 'other'])));
  await denied(record({ ...scans(ids(3)), scannedIds: ids(2) }));
});

test('only the guard of the patrol writes it, and fixed fields stay', async () => {
  await ok(begin());
  await denied(record(scans(ids(1)), GUARD2));
  await denied(record(scans(ids(1)), OFFICER));
  await denied(record({ expected: ids(1) }));
  await denied(record({ guardName: 'אחר' }));
  await denied(deleteDoc(doc(t.as(GUARD), PATH)));
});

test('the start is refused on bad fields', async () => {
  for (const bad of [{ guardUid: GUARD2 }, { guardName: 'אחר' }, { expected: [] }, { expected: ids(101) }, scans(ids(1)), { status: 'done' }, { startedAt: Timestamp.now() }, { extra: 1 }]) {
    await denied(begin(bad));
  }
  await denied(setDoc(doc(t.as(INACTIVE), PATH), start({ guardUid: INACTIVE, guardName: NAMES[INACTIVE] })));
});

test('cancel, and then nothing changes', async () => {
  await ok(begin());
  const cancel = { status: 'cancelled', clientEnd: Timestamp.now(), endedAt: now() };
  await ok(record(cancel));
  await denied(record(scans(ids(1))));
  await denied(record(cancel));
});

test('the officer and the guard of the patrol read it, others do not', async () => {
  await ok(begin());
  await ok(getDoc(doc(t.as(GUARD), PATH)));
  await ok(getDoc(doc(t.as(OFFICER), PATH)));
  for (const uid of [GUARD2, INACTIVE, null]) await denied(getDoc(doc(t.as(uid), PATH)));
  await ok(getDocs(collection(t.as(OFFICER), 'patrols')));
  await denied(getDocs(collection(t.as(GUARD), 'patrols')));
});

test('a patrol that is not on the server yet: no document, not an error', async () => {
  await ok(getDoc(doc(t.as(GUARD), PATH)));
  // האזנה שהתחילה לפני ההתחלה ממשיכה, ומקבלת את הסיור כשהוא מגיע.
  await new Promise((resolve, reject) => {
    let first = true;
    const stop = onSnapshot(doc(t.as(GUARD), PATH), (s) => {
      if (s.exists()) { stop(); resolve(); } else if (first) { first = false; begin().catch(reject); }
    }, reject);
  });
  for (const uid of [INACTIVE, null]) await denied(getDoc(doc(t.as(uid), `patrols/${id20('N')}`)));
});

// ---- נקודות ביקורת וברקודי התחלה וסיום ----

const cp = (code, over = {}) => ({ pointId: 'p', name: 'שער 1', codeHash: hash(code), active: true, updatedBy: OFFICER, updatedAt: now(), ...over });
const marker = (code, over = {}) => ({ kind: 'start', codeHash: hash(code), updatedBy: OFFICER, updatedAt: now(), ...over });

test('a checkpoint is saved with its code; an existing sticker of any format up to 200', async () => {
  await t.seed({ 'points/p': { name: 'p' } });
  const save = (uid, code, c = cp(code)) => t.batch(uid, [['checkpoints/p', c], ['checkpointCodes/p', { code }]]);
  for (const code of ['NG1:' + id20('a'), 'https://example.com/שער?x=1', 'x'.repeat(200)]) await ok(save(OFFICER, code));
  await ok(setDoc(doc(t.as(OFFICER), 'checkpoints/p'), cp('x'.repeat(200), { active: false }))); // בלי קוד חדש
  await denied(save(OFFICER, ''));
  await denied(save(OFFICER, 'x'.repeat(201)));
  await denied(save(OFFICER, 'a', cp('b')));
  await denied(save(OFFICER, 'a', cp('a', { pointId: 'q' })));
  await denied(save(GUARD, 'a', cp('a', { updatedBy: GUARD })));
  await denied(setDoc(doc(t.as(OFFICER), 'checkpointCodes/p'), { code: 'new' })); // בלי ה-hash
  await denied(t.batch(OFFICER, [['checkpoints/none', cp('a', { pointId: 'none' })], ['checkpointCodes/none', { code: 'a' }]]));
});

test('start and end markers are saved with their code', async () => {
  const save = (kind, code, m, uid = OFFICER) => t.batch(uid, [[`patrolMarkers/${kind}`, m], [`patrolMarkerCodes/${kind}`, { code }]]);
  await ok(save('start', 'S', marker('S')));
  await ok(save('end', 'E', marker('E', { kind: 'end' })));
  await denied(save('middle', 'M', marker('M', { kind: 'middle' })));
  await denied(save('start', 'S', marker('other')));
  await denied(save('start', 'S', marker('S', { kind: 'end' })));
  await denied(save('start', 'x'.repeat(201), marker('x'.repeat(201))));
  await denied(save('start', 'S', marker('S', { updatedBy: GUARD }), GUARD));
});

test('active users read the hash; only the officer reads the code', async () => {
  await t.seed({ 'checkpoints/p': cp('a'), 'checkpointCodes/p': { code: 'a' }, 'patrolMarkers/start': marker('S'), 'patrolMarkerCodes/start': { code: 'S' } });
  for (const p of ['checkpoints/p', 'patrolMarkers/start']) {
    await ok(getDoc(doc(t.as(GUARD), p)));
    await denied(getDoc(doc(t.as(INACTIVE), p)));
  }
  for (const p of ['checkpointCodes/p', 'patrolMarkerCodes/start']) {
    await ok(getDoc(doc(t.as(OFFICER), p)));
    await denied(getDoc(doc(t.as(GUARD), p)));
  }
});
