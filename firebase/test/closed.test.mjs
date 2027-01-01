// מי שלא מחובר, או שהושבת, לא קורא ולא כותב בשום אוסף. מסמכים שלמים ונכונים, כדי
// שהדחייה תבוא מההרשאה ולא משדה חסר: אותם נתונים עוברים אצל משתמש פעיל.
import test from 'node:test';
import { doc, getDoc, Timestamp } from 'firebase/firestore';
import { check, denied, GUARD, hash, id20, INACTIVE, NAMES, now, OFFICER, ok, photo, report, SHIFT, setup } from './helpers.mjs';

const t = setup('closed');
const by = (uid) => ({ updatedBy: uid, updatedAt: now() });
const own = (uid) => ({ guardUid: uid, guardName: NAMES[uid] });
const R = id20('R');

/** כתיבות שמותרות לשומר או לקב"ט פעיל, בשם `uid`. */
const writes = {
  report: [GUARD, (u) => [[`reports/${R}`, report(own(u))]]],
  photo: [GUARD, (u) => [[`reportPhotos/${R}-1`, photo(R, u)]]],
  check: [GUARD, (u) => [['checks/c1', check(own(u))]]],
  patrol: [GUARD, (u) => [[`patrols/${id20('P')}`, {
    ...own(u), shift: SHIFT, clientStart: Timestamp.now(), startedAt: now(), status: 'active',
    route: false, expected: ['p'], scannedIds: [], scans: [],
  }]]],
  point: [OFFICER, (u) => [['points/new', { areaId: 'a', layerId: 'l', x: 1, y: 2, name: 'שער', desc: '', details: [], ...by(u) }]]],
  template: [OFFICER, (u) => [['checklist/main', { items: [], ...by(u) }]]],
  checkpoint: [OFFICER, (u) => [
    ['checkpoints/p', { pointId: 'p', name: 'שער', codeHash: hash('a'), active: true, ...by(u) }], ['checkpointCodes/p', { code: 'a' }]]],
  marker: [OFFICER, (u) => [['patrolMarkers/start', { kind: 'start', codeHash: hash('a'), ...by(u) }], ['patrolMarkerCodes/start', { code: 'a' }]]],
};
const seedRefs = () => t.seed({ 'areas/a': { name: 'a' }, 'layers/l': { name: 'l' }, 'points/p': { name: 'p' } });

for (const [name, [who, make]] of Object.entries(writes)) {
  test(`writing a ${name}: an active user may, others may not`, async () => {
    await seedRefs();
    await denied(t.batch(null, make(who)));
    await denied(t.batch(INACTIVE, make(INACTIVE)));
    // גם קב"ט שהושבת.
    await t.seed({ 'users/off': { name: 'קב"ט מושבת', role: 'officer', active: false } });
    NAMES.off = 'קב"ט מושבת';
    await denied(t.batch('off', make('off')));
    await ok(t.batch(who, make(who)));
  });
}

test('no collection is read without an active user', async () => {
  const paths = ['maps/site', 'mapImages/site', 'areas/a', 'layers/l', 'points/p', 'checklist/main', 'checks/c', `reports/${R}`,
    `reports/${R}/versions/1`, `reportPhotos/${R}-1`, 'checkpoints/p', 'checkpointCodes/p', 'patrolMarkers/start', 'patrolMarkerCodes/start',
    `patrols/${id20('P')}`, 'users/' + GUARD, 'userPrivate/' + GUARD, 'audit/a'];
  await t.seed(Object.fromEntries(paths.filter((p) => !p.startsWith('users/')).map((p) => [p, { guardUid: GUARD }])));
  for (const p of paths) {
    await ok(getDoc(doc(t.as(OFFICER), p)));
    await denied(getDoc(doc(t.as(INACTIVE), p)));
    await denied(getDoc(doc(t.as(null), p)));
  }
});
