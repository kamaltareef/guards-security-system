export type XY = { x: number; y: number };

/** maps/{id} – תמונת בסיס. כרגע רק 'site' (הצילום האווירי); בהמשך מפות פנים למבנים. */
export type SiteMap = {
  id: string;
  name: string;
  image: string; // מסמך התמונה ב-Firestore (mapImages/...)
  width: number;
  height: number;
  /** האזור של האתר בתוך התמונה – אליו מתמקדים במסך "כל האתר". */
  focus: { x1: number; y1: number; x2: number; y2: number };
};

/** areas/{id} – מערך. poly הוא פוליגון על מפת האתר; null לשטח החיצוני. */
export type Area = { id: string; name: string; order: number; poly: XY[] | null };

/**
 * תת-שכבה. בלי color / icon – לפי השכבה. fill: סימון של עיגול בצבע color עם fill בפנים, בלי אייקון.
 * group: תתי-שכבה שמוצגות בבורר כבחירה אחת (למשל "ארונות אדומים").
 */
export type SubLayer = { id: string; name: string; group?: string; color?: string; icon?: string; fill?: string };

/** layers/{id} */
export type Layer = { id: string; name: string; color: string; icon: string; order: number; subs?: SubLayer[] };

/** points/{id}. status: 'demo' – נקודה לדוגמה, 'partial' – מיקום אמיתי ופרטים חסרים. */
export type MapPoint = {
  id: string;
  areaId: string;
  layerId: string;
  subId?: string; // תת-שכבה, בשכבות שיש להן
  x: number;
  y: number;
  name: string;
  desc: string;
  details: { k: string; v: string }[];
  status?: 'demo' | 'partial';
};

export type MapData = { site: SiteMap; areas: Area[]; layers: Layer[]; points: MapPoint[] };
