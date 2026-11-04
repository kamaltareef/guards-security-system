// משמש גם את הסקריפטים ב-scripts/ (Node מריץ TypeScript ישירות).

/** ת.ז ל-9 ספרות, או null אם לא תקינה (כולל ספרת ביקורת). */
export function normalizeIsraeliId(raw: unknown): string | null {
  const s = String(raw ?? '').replace(/\D/g, '');
  if (s.length < 5 || s.length > 9) return null;
  const id = s.padStart(9, '0');
  let sum = 0;
  for (let i = 0; i < 9; i++) {
    let d = Number(id[i]) * ((i % 2) + 1);
    if (d > 9) d -= 9;
    sum += d;
  }
  return sum % 10 === 0 ? id : null;
}

// הכניסה היא עם ת.ז בלבד (החלטת הקב"ט). Firebase Auth דורש אימייל וסיסמה, אז שניהם נגזרים מהת.ז.
// זה לא סוד: מה שחוסם גישה הוא המסמך users/{uid} עם active, שרק הקב"ט יוצר.
export function idToEmail(id: string): string {
  return `${id}@guards.invalid`;
}
export function idToPassword(id: string): string {
  return `pkh-${id}`;
}

/** מספר נייד ישראלי כ-10 ספרות (05XXXXXXXX), או null אם לא תקין. מקבל גם +972 / 972 ומקפים. */
export function normalizeIsraeliMobile(raw: unknown): string | null {
  let s = String(raw ?? '').replace(/[^\d+]/g, '');
  if (s.startsWith('+972')) s = `0${s.slice(4)}`;
  else if (s.startsWith('972')) s = `0${s.slice(3)}`;
  return /^05\d{8}$/.test(s) ? s : null;
}
