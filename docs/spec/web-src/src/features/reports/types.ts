// סוגי הדיווח – כמו RTYPES באב-טיפוס. הכללים נאכפים גם ב-firestore.rules (validReport).
export type ReportType = 'close' | 'open' | 'patrol' | 'incident' | 'problem';

/** אחרי "אזעקה נדרכה" בסגירת שערים: מה נדרך. */
export type AlarmMode = 'full' | 'house2' | 'house1';

export const ALARM_MODES: Record<AlarmMode, string> = {
  full: 'דריכה מלאה',
  house2: 'דרוכה לבית 2',
  house1: 'דרוכה לבית 1',
};

export const ALARM_MODE_ORDER = Object.keys(ALARM_MODES) as AlarmMode[];

export const REPORT_TYPES: Record<ReportType, {
  name: string;
  color: string;
  icon: string;
  photos: boolean;
  /** תווית תיבת הסימון של האזעקה, לסוגים שיש בהם. */
  alarm?: string;
  /** אחרי סימון האזעקה בוחרים גם סוג דריכה (ALARM_MODES). */
  alarmModes?: boolean;
}> = {
  close: { name: 'סגירת שערים', color: '#2B74D0', icon: 'lock', photos: true, alarm: 'אזעקה נדרכה', alarmModes: true },
  open: { name: 'פתיחת שערים', color: '#1F8A50', icon: 'unlock', photos: true, alarm: 'אזעקה נוטרלה' },
  patrol: { name: 'סיור', color: '#55687A', icon: 'walk', photos: false },
  incident: { name: 'אירוע חריג', color: '#D93A3F', icon: 'alert', photos: true },
  problem: { name: 'בעיה / תקלה', color: '#C9771A', icon: 'wrench', photos: true },
};

export const TYPE_ORDER = Object.keys(REPORT_TYPES) as ReportType[];

export type ReportPhoto = { path: string; w: number; h: number };

/** reports/{id} */
export type Report = {
  id: string;
  type: ReportType;
  guardUid: string;
  guardName: string;
  time: Date; // clientTime – מתי השומר שלח
  shift: string; // המשמרת (YYYY-MM-DD של תחילת הלילה)
  note: string;
  alarm: boolean | null;
  alarmMode: AlarmMode | null; // רק בסגירת שערים כשהאזעקה נדרכה
  photos: ReportPhoto[];
  pending: boolean; // נשמר במכשיר ועוד לא הגיע לשרת
  localPhotos?: Blob[]; // דיווח שממתין בתור – התמונות עדיין רק בטלפון
};
