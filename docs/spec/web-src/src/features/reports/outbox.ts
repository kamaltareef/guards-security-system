import { useSyncExternalStore } from 'react';
import { clear, createStore, del, entries, set } from 'idb-keyval';
import { doc, getDocFromServer, setDoc, writeBatch } from 'firebase/firestore';
import { db } from '../../lib/firebase';
import type { Profile } from '../../lib/types';
import { addCheck } from '../checklist/data';
import type { ChecklistItem } from '../checklist/types';
import { photoDoc, photoPath, reportDoc } from './data';
import type { AlarmMode, ReportType } from './types';

// תור הדיווחים עם תמונות. כל דיווח כזה נשמר קודם בטלפון (IndexedDB), ונשלח כשיש קליטה:
// התמונות עולות אחת אחת ל-reportPhotos (מה שעלה מסומן), ואז נכתב הדיווח. אם השליחה נקטעת – ממשיכים מאותה נקודה.

export type OutboxEntry = {
  id: string; // מזהה הדיווח ב-Firestore – קבוע מהרגע שנשמר
  guardUid: string;
  type: ReportType;
  note: string;
  alarm: boolean | null;
  alarmMode?: AlarmMode | null; // חסר ברשומות שנשמרו בתור לפני שהשדה נוסף
  photos: { blob: Blob; w: number; h: number; uploaded: boolean }[];
  shift: string;
  clientTime: number;
  checkItem?: ChecklistItem;
};

const store = createStore('pkh-outbox', 'reports');
const listeners = new Set<() => void>();
let snapshot: OutboxEntry[] = [];

async function refresh() {
  try {
    snapshot = (await entries<string, OutboxEntry>(store)).map(([, e]) => e).sort((a, b) => a.clientTime - b.clientTime);
  } catch {
    snapshot = [];
  }
  listeners.forEach((l) => l());
}
void refresh();

/** הדיווחים שממתינים בטלפון, מתעדכן בזמן אמת. */
export function useOutbox(): OutboxEntry[] {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => listeners.delete(l);
    },
    () => snapshot,
  );
}

export async function enqueue(entry: OutboxEntry) {
  await set(entry.id, entry, store);
  await refresh();
}

export async function clearOutbox() {
  try { await clear(store); } catch { /* אין IndexedDB */ }
}

export const isQueued = (id: string) => snapshot.some((e) => e.id === id);

let running: Promise<void> | null = null;

/** שולח את כל מה שממתין (של המשתמש המחובר). בטוח לקרוא לזה הרבה פעמים. */
export function flushOutbox(profile: Profile): Promise<void> {
  if (!navigator.onLine) return Promise.resolve();
  running ??= (async () => {
    for (const entry of snapshot.filter((e) => e.guardUid === profile.uid)) {
      try {
        await sendEntry(profile, entry);
      } catch {
        // נשאר בתור ננסה שוב אחר כך (חזרת קליטה, פתיחת האפליקציה, או כל דקה).
      }
    }
  })().finally(async () => {
    running = null;
    await refresh();
  });
  return running;
}

async function sendEntry(profile: Profile, entry: OutboxEntry) {
  for (const [i, p] of entry.photos.entries()) {
    if (p.uploaded) continue;
    await withTimeout(setDoc(doc(db, photoPath(entry.id, i)), await photoDoc(entry.guardUid, entry.id, p.blob)));
    p.uploaded = true;
    await set(entry.id, entry, store);
  }

  const reportRef = doc(db, 'reports', entry.id);
  // אם הדיווח כבר נכתב בניסיון קודם (והמחיקה מהתור לא הספיקה) – לא כותבים שוב.
  const existing = await getDocFromServer(reportRef);
  if (!existing.exists()) {
    const time = new Date(entry.clientTime);
    const batch = writeBatch(db);
    batch.set(reportRef, reportDoc(profile, {
      type: entry.type,
      note: entry.note,
      alarm: entry.alarm,
      alarmMode: entry.alarmMode ?? null,
      photos: entry.photos.map((p, i) => ({ path: photoPath(entry.id, i), w: p.w, h: p.h })),
      shift: entry.shift,
      time,
    }));
    if (entry.checkItem) addCheck(batch, profile, entry.shift, entry.checkItem, entry.id, time);
    await withTimeout(batch.commit());
  }
  await del(entry.id, store);
}

// בלי קליטה אמיתית Firestore מחכה לשרת בלי סוף. אחרי דקה מוותרים, והדיווח נשאר בתור לבדיקה הבאה.
function withTimeout<T>(p: Promise<T>): Promise<T> {
  return Promise.race([p, new Promise<T>((_, reject) => setTimeout(() => reject(new Error('timeout')), 60_000))]);
}
