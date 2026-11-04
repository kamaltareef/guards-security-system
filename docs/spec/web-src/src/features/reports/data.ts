import { useEffect, useState } from 'react';
import {
  Bytes, collection, doc, getDoc, onSnapshot, orderBy, query, serverTimestamp, Timestamp, where, writeBatch,
} from 'firebase/firestore';
import { db } from '../../lib/firebase';
import type { Profile } from '../../lib/types';
import { addCheck } from '../checklist/data';
import { shiftKey } from '../checklist/shift';
import type { ChecklistItem } from '../checklist/types';
import { enqueue, flushOutbox, isQueued } from './outbox';
import type { DraftPhoto } from './photos';
import { REPORT_TYPES, type AlarmMode, type Report, type ReportPhoto, type ReportType } from './types';

export type Draft = { type: ReportType | null; note: string; alarm: boolean; alarmMode: AlarmMode | null; photos: DraftPhoto[] };

export const emptyDraft = (): Draft => ({ type: null, note: '', alarm: false, alarmMode: null, photos: [] });

/** בדיקות הטופס, כמו sendReport באב-טיפוס. מחזיר הודעת שגיאה או ''. */
export function validateDraft(d: Draft): string {
  if ((d.type === 'close' || d.type === 'open') && !d.photos.length) return 'צריך לצרף לפחות תמונה אחת של השערים.';
  if (d.type && REPORT_TYPES[d.type].alarmModes && d.alarm && !d.alarmMode) return 'צריך לבחור איך האזעקה נדרכה.';
  if (d.type === 'incident' && !d.note.trim()) return 'צריך לכתוב מה קרה.';
  if (d.type === 'problem' && !d.note.trim()) return 'צריך לכתוב מה הבעיה.';
  return '';
}

/** תמונות הדיווח נשמרות ב-Firestore (התוכנית החינמית לא כוללת Storage): מסמך לכל תמונה. */
export const photoPath = (reportId: string, i: number) => `reportPhotos/${reportId}-${i + 1}`;

/** המסמך reportPhotos/{reportId}-{n} (ראו firestore.rules). */
export async function photoDoc(guardUid: string, reportId: string, blob: Blob) {
  return { reportId, guardUid, data: Bytes.fromUint8Array(new Uint8Array(await blob.arrayBuffer())) };
}

export async function loadPhoto(path: string): Promise<Blob> {
  const data = (await getDoc(doc(db, path))).get('data') as Bytes | undefined;
  if (!data) throw new Error('photo missing');
  return new Blob([data.toUint8Array() as Uint8Array<ArrayBuffer>], { type: 'image/jpeg' });
}

/** המסמך reports/{id} (ראו validReport ב-firestore.rules). */
export function reportDoc(profile: Profile, r: {
  type: ReportType; note: string; alarm: boolean | null; alarmMode: AlarmMode | null; photos: ReportPhoto[]; shift: string; time: Date;
}) {
  return {
    type: r.type,
    guardUid: profile.uid,
    guardName: profile.name,
    note: r.note,
    alarm: r.alarm,
    alarmMode: r.alarmMode,
    photos: r.photos,
    shift: r.shift,
    clientTime: Timestamp.fromDate(r.time),
    createdAt: serverTimestamp(),
  };
}

/**
 * שולח דיווח. checkItem – משימה בצ'ק ליסט שמסתמנת יחד איתו.
 * עם תמונות: נשמר קודם בתור בטלפון (outbox) ונשלח משם – גם בלי קליטה הוא לא הולך לאיבוד.
 * בלי תמונות: נכתב ל-Firestore, שמחזיק בעצמו את הכתיבה עד שחוזרת הקליטה.
 * 'queued' – נשמר בטלפון ויישלח כשתחזור הקליטה.
 */
export async function sendReport(profile: Profile, d: Draft, checkItem?: ChecklistItem): Promise<'sent' | 'queued'> {
  const t = REPORT_TYPES[d.type!];
  const reportRef = doc(collection(db, 'reports'));
  const time = new Date();
  const shift = shiftKey(time);
  const note = d.note.trim();
  const alarm = t.alarm ? d.alarm : null;
  const alarmMode = t.alarmModes && d.alarm ? d.alarmMode : null;
  // תמונה שסיימה להידחס אחרי מעבר לסוג בלי תמונות לא נשלחת.
  const photos = t.photos ? d.photos : [];

  if (photos.length) {
    await enqueue({
      id: reportRef.id,
      guardUid: profile.uid,
      type: d.type!,
      note,
      alarm,
      alarmMode,
      photos: photos.map((p) => ({ blob: p.blob, w: p.w, h: p.h, uploaded: false })),
      shift,
      clientTime: time.getTime(),
      checkItem,
    });
    await flushOutbox(profile);
    return isQueued(reportRef.id) ? 'queued' : 'sent';
  }

  const batch = writeBatch(db);
  batch.set(reportRef, reportDoc(profile, { type: d.type!, note, alarm, alarmMode, photos: [], shift, time }));
  if (checkItem) addCheck(batch, profile, shift, checkItem, reportRef.id, time);
  const write = batch.commit();
  if (!navigator.onLine) {
    write.catch(() => {});
    return 'queued';
  }
  await write;
  return 'sent';
}

/** היומן המשותף: כל הדיווחים של כל השומרים בטווח לילות (from–to, כולל), מתעדכן בזמן אמת. */
export function useShiftReports(from: string, to: string): Report[] | null | 'error' {
  const [reports, setReports] = useState<Report[] | null | 'error'>(null);

  useEffect(() => {
    setReports(null);
    return onSnapshot(
      query(collection(db, 'reports'), where('shift', '>=', from), where('shift', '<=', to), orderBy('shift')),
      { includeMetadataChanges: true },
      (snap) => setReports(snap.docs.map((d) => {
        const r = d.data();
        return {
          id: d.id,
          type: r.type,
          guardUid: r.guardUid,
          guardName: r.guardName,
          time: (r.clientTime as Timestamp).toDate(),
          shift: r.shift,
          note: r.note ?? '',
          alarm: r.alarm ?? null,
          alarmMode: r.alarmMode ?? null,
          photos: r.photos ?? [],
          pending: d.metadata.hasPendingWrites,
        };
      })),
      () => setReports('error'),
    );
  }, [from, to]);

  return reports;
}

/**
 * תמונות דיווח כ-object URLs. מ-Firestore (שגם שומר אותן במטמון בטלפון);
 * לדיווח שעוד ממתין בטלפון – ישר מהקבצים המקומיים (local).
 */
export function usePhotoUrls(paths: string[], local?: Blob[]): (string | null)[] {
  const key = local ? `local:${local.length}` : paths.join('|');
  const [urls, setUrls] = useState<(string | null)[]>([]);

  useEffect(() => {
    let cancelled = false;
    const made: string[] = [];
    if (local) {
      const u = local.map((b) => URL.createObjectURL(b));
      made.push(...u);
      setUrls(u);
    } else {
      setUrls(paths.map(() => null));
      paths.forEach((p, i) => {
        loadPhoto(p).then((blob) => {
          if (cancelled) return;
          const u = URL.createObjectURL(blob);
          made.push(u);
          setUrls((prev) => prev.map((v, j) => (j === i ? u : v)));
        }).catch(() => {});
      });
    }
    return () => {
      cancelled = true;
      made.forEach((u) => URL.revokeObjectURL(u));
    };
  }, [key]);

  return urls;
}
