import test from 'node:test';
import { collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, Timestamp, updateDoc, where } from 'firebase/firestore';
import { check, denied, GUARD, GUARD2, id20, INACTIVE, now, OFFICER, ok, report, SHIFT, setup } from './helpers.mjs';

const t = setup('map');
const point = (over = {}) => ({ areaId: 'a', layerId: 'l', x: 1, y: 2, name: 'שער 1', desc: '', details: [{ k: 'א', v: 'ב' }], updatedBy: OFFICER, updatedAt: now(), ...over });
const seedMap = () => t.seed({ 'maps/site': { name: 'x' }, 'mapImages/site': { a: 1 }, 'areas/a': { name: 'a' }, 'layers/l': { name: 'l' }, 'points/p': { name: 'p' } });

test('active users read the map; nobody writes it except points', async () => {
  await seedMap();
  for (const p of ['maps/site', 'mapImages/site', 'areas/a', 'layers/l', 'points/p']) {
    await ok(getDoc(doc(t.as(GUARD), p)));
    await denied(getDoc(doc(t.as(INACTIVE), p)));
    await denied(getDoc(doc(t.as(null), p)));
    if (!p.startsWith('points')) await denied(setDoc(doc(t.as(OFFICER), p), { name: 'y' }));
  }
});

test('the officer saves and deletes points', async () => {
  await seedMap();
  const ref = doc(t.as(OFFICER), `points/${id20('p')}`);
  await ok(setDoc(ref, point()));
  await ok(setDoc(ref, point({ subId: 's', x: 10000 })));
  for (const bad of [{ areaId: 'none' }, { layerId: 'none' }, { x: -1 }, { y: 10001 }, { name: '  ' }, { name: 'x'.repeat(101) }, { desc: 'x'.repeat(1001) }, { status: 'demo' }, { updatedBy: GUARD }, { updatedAt: Timestamp.now() }]) {
    await denied(setDoc(ref, point(bad)));
  }
  await denied(setDoc(doc(t.as(GUARD), 'points/g'), point({ updatedBy: GUARD })));
  await denied(deleteDoc(doc(t.as(GUARD), 'points/p')));
  await ok(deleteDoc(ref));
});

test('checklist: everyone reads, the officer writes', async () => {
  const d = (by, items = []) => ({ items, updatedBy: by, updatedAt: now() });
  await ok(setDoc(doc(t.as(OFFICER), 'checklist/main'), d(OFFICER)));
  await ok(getDoc(doc(t.as(GUARD), 'checklist/main')));
  await denied(getDoc(doc(t.as(INACTIVE), 'checklist/main')));
  await denied(setDoc(doc(t.as(GUARD), 'checklist/main'), d(GUARD)));
  await denied(setDoc(doc(t.as(OFFICER), 'checklist/main'), d(OFFICER, Array(51).fill({ id: 'x' }))));
});

test('checks: in your own name, once, and never changed', async () => {
  const db = t.as(GUARD);
  await ok(setDoc(doc(db, 'checks/c1'), check()));
  await ok(getDocs(query(collection(t.as(GUARD2), 'checks'), where('shift', '==', SHIFT))));
  await denied(getDocs(query(collection(t.as(INACTIVE), 'checks'), where('shift', '==', SHIFT))));
  await denied(updateDoc(doc(db, 'checks/c1'), { title: 'x' }));
  await denied(deleteDoc(doc(t.as(OFFICER), 'checks/c1')));
  for (const bad of [{ guardUid: GUARD2 }, { guardName: 'אחר' }, { shift: '1.1.2027' }, { clientTime: Timestamp.fromMillis(Date.now() + 10 * 60_000) }, { at: Timestamp.now() }, { extra: 1 }]) {
    await denied(setDoc(doc(db, 'checks/c2'), check(bad)));
  }
});

test('a check of a report needs that report, by the same guard', async () => {
  const id = id20('R');
  await denied(t.batch(GUARD, [['checks/c1', check({ reportId: id })]]));
  await ok(t.batch(GUARD, [[`reports/${id}`, report()], ['checks/c1', check({ reportId: id })]]));
  await denied(t.batch(GUARD2, [['checks/c2', check({ reportId: id, guardUid: GUARD2, guardName: 'שומר שני' })]]));
});
