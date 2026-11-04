// משמרת אחת בלילה, 21:00–05:00. משמרת מזוהה לפי תאריך תחילתה (YYYY-MM-DD).
// כל מה שקורה לפני 12:00 בצהריים שייך ללילה של אתמול.
export const SHIFT_HOURS = '21:00–05:00';
const CUTOFF_HOUR = 12;

const pad = (n: number) => String(n).padStart(2, '0');
const toKey = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const fromKey = (key: string) => {
  const [y, m, d] = key.split('-').map(Number);
  return new Date(y, m - 1, d);
};

export function shiftKey(at = new Date()): string {
  const d = new Date(at);
  if (d.getHours() < CUTOFF_HOUR) d.setDate(d.getDate() - 1);
  return toKey(d);
}

export function addNights(key: string, n: number): string {
  const d = fromKey(key);
  d.setDate(d.getDate() + n);
  return toKey(d);
}

/** "7.10–8.10". טווח – להציג בתוך dir="ltr" כדי שלא יתהפך בעברית. */
export function shiftDates(key: string): string {
  const start = fromKey(key);
  const end = fromKey(addNights(key, 1));
  return `${start.getDate()}.${start.getMonth() + 1}–${end.getDate()}.${end.getMonth() + 1}`;
}

const DAY_LETTERS = ['א׳', 'ב׳', 'ג׳', 'ד׳', 'ה׳', 'ו׳', 'ש׳'];

/** יום ראשון של השבוע שבו מתחיל הלילה. */
export function weekStart(key: string): string {
  const d = fromKey(key);
  d.setDate(d.getDate() - d.getDay());
  return toKey(d);
}

/** שבעת הלילות של השבוע, מראשון עד שבת. */
export const weekNights = (start: string) => Array.from({ length: 7 }, (_, i) => addNights(start, i));

/** אות היום ותאריך קצר של תחילת הלילה: { day: 'ה׳', date: '8.10' }. */
export function nightLabel(key: string) {
  const d = fromKey(key);
  return { day: DAY_LETTERS[d.getDay()], date: `${d.getDate()}.${d.getMonth() + 1}` };
}
