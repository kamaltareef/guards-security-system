export const fmtDate = (d: Date) => d.toLocaleDateString('he-IL');
export const fmtTime = (d: Date) => d.toLocaleTimeString('he-IL', { hour: '2-digit', minute: '2-digit' });

/** אות ראשונה של השם הפרטי ושל שם המשפחה. */
export function initials(name: string): string {
  return name.split(' ').filter(Boolean).slice(0, 2).map((w) => w[0]).join('');
}
