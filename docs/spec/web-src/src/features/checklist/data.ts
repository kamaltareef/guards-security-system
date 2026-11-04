import { useEffect, useState } from 'react';
import {
  collection, doc, onSnapshot, query, serverTimestamp, setDoc, Timestamp, where, writeBatch, type WriteBatch,
} from 'firebase/firestore';
import { db } from '../../lib/firebase';
import type { Profile } from '../../lib/types';
import type { ReportType } from '../reports/types';
import { DEFAULT_TEMPLATE, type Check, type ChecklistItem, type Template } from './types';

const templateRef = () => doc(db, 'checklist', 'main');

export function useTemplate(): Template | null {
  const [t, setT] = useState<Template | null>(null);
  useEffect(() => onSnapshot(
    templateRef(),
    // עד שהקב"ט שומר רשימה המסמך לא קיים – מציגים מיד את ברירת המחדל (גם בלי קליטה), ומתעדכנים כשמגיע מהשרת.
    (s) => setT(s.exists() ? { items: s.get('items') ?? [] } : DEFAULT_TEMPLATE),
    () => setT(DEFAULT_TEMPLATE),
  ), []);
  return t;
}

export async function saveTemplate(profile: Profile, items: ChecklistItem[]) {
  await setDoc(templateRef(), { items, updatedBy: profile.uid, updatedAt: serverTimestamp() });
}

/** הסימונים של משמרת, מכל השומרים. */
export function useChecks(shift: string): Check[] | null {
  const [checks, setChecks] = useState<Check[] | null>(null);
  useEffect(() => {
    setChecks(null);
    return onSnapshot(
      query(collection(db, 'checks'), where('shift', '==', shift)),
      (s) => setChecks(
        s.docs
          .map((d) => ({
            id: d.id,
            shift: d.get('shift'),
            itemId: d.get('itemId'),
            title: d.get('title'),
            guardName: d.get('guardName'),
            time: (d.get('clientTime') as Timestamp).toDate(),
            reportId: d.get('reportId'),
          }))
          .sort((a, b) => a.time.getTime() - b.time.getTime()),
      ),
      () => setChecks([]),
    );
  }, [shift]);
  return checks;
}

/** הסימון הראשון של כל משימה. */
export function doneByItem(checks: Check[]): Map<string, Check> {
  const m = new Map<string, Check>();
  for (const c of checks) if (!m.has(c.itemId)) m.set(c.itemId, c);
  return m;
}

/** המשימה הראשונה שעוד לא בוצעה (וגם לא ממתינה בתור) ומסומנת דרך דיווח מהסוג הזה. */
export function itemForReport(
  template: Template | null, checks: Check[] | null, pending: Set<string>, type: ReportType,
): ChecklistItem | undefined {
  if (!template || !checks) return undefined;
  const done = doneByItem(checks);
  return template.items.find((i) => i.link === type && !done.has(i.id) && !pending.has(i.id));
}

/** משימות של המשמרת שמחכות בתור בטלפון (דיווח עם תמונות שעוד לא נשלח). */
export function pendingItemIds(outbox: { shift: string; checkItem?: ChecklistItem }[], shift: string): Set<string> {
  return new Set(outbox.filter((e) => e.shift === shift && e.checkItem).map((e) => e.checkItem!.id));
}

/** מוסיף סימון "בוצע" ל-batch (יחד עם הדיווח, אם יש). time – מתי בוצע בפועל (לדיווח שחיכה בתור). */
export function addCheck(batch: WriteBatch, profile: Profile, shift: string, item: ChecklistItem, reportId?: string, time = new Date()) {
  batch.set(doc(collection(db, 'checks')), {
    shift,
    itemId: item.id,
    title: item.title,
    guardUid: profile.uid,
    guardName: profile.name,
    clientTime: Timestamp.fromDate(time),
    at: serverTimestamp(),
    ...(reportId ? { reportId } : {}),
  });
}

/** סימון "בוצע" למשימה בלי דיווח. בלי קליטה – נשמר במכשיר ונשלח אחר כך. */
export async function markDone(profile: Profile, shift: string, item: ChecklistItem): Promise<'sent' | 'queued'> {
  const batch = writeBatch(db);
  addCheck(batch, profile, shift, item);
  const write = batch.commit();
  if (!navigator.onLine) {
    write.catch(() => {});
    return 'queued';
  }
  await write;
  return 'sent';
}
