import type { ReportType } from '../reports/types';

/**
 * משימה ברשימה. link קובע איך היא מסומנת:
 * - null: סימון "בוצע" פשוט.
 * - 'patrol': לחיצה אחת – נרשם גם דיווח סיור ביומן.
 * - 'close' / 'open': רק דרך דיווח עם תמונות; המשימה מסתמנת אוטומטית כשהדיווח נשלח.
 */
export type ItemLink = Extract<ReportType, 'close' | 'open' | 'patrol'> | null;

export type ChecklistItem = {
  id: string;
  title: string;
  /** שעה להכוונה בלבד ("21:30"). אין סימון איחור – התזמון גמיש. */
  time: string;
  link: ItemLink;
};

/** checklist/main */
export type Template = { items: ChecklistItem[] };

/** checks/{id} – סימון "בוצע" של משימה במשמרת. */
export type Check = {
  id: string;
  shift: string;
  itemId: string;
  title: string;
  guardName: string;
  time: Date;
  reportId?: string;
};

// עד שהקב"ט שומר רשימה משלו.
export const DEFAULT_TEMPLATE: Template = {
  items: [
    { id: 'close', title: 'סגירת שערים', time: '21:30', link: 'close' },
    { id: 'patrol', title: 'סיור', time: '22:00', link: 'patrol' },
    { id: 'open', title: 'פתיחת שערים', time: '05:00', link: 'open' },
  ],
};
