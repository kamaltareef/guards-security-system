import { useEffect, useState } from 'react';

// מצב בהיר / כהה. הטוקנים ב-global.css כבר תומכים ב-:root[data-theme="light" | "dark"] (מהאב-טיפוס).
// בלי בחירה – לפי הגדרת הטלפון. הבחירה נשמרת במכשיר; index.html מחיל אותה לפני הציור הראשון.
export type Theme = 'light' | 'dark';

const KEY = 'pkh_theme';
const BAR_COLOR: Record<Theme, string> = { light: '#FFFFFF', dark: '#16222D' };
const systemDark = () => matchMedia('(prefers-color-scheme: dark)');

function effective(): Theme {
  const t = document.documentElement.dataset.theme;
  if (t === 'light' || t === 'dark') return t;
  return systemDark().matches ? 'dark' : 'light';
}

function apply(t: Theme) {
  document.documentElement.dataset.theme = t;
  document.querySelector('meta[name="theme-color"]')?.setAttribute('content', BAR_COLOR[t]);
}

export function useTheme(): [Theme, () => void] {
  const [theme, setThemeState] = useState<Theme>(effective);

  // כל עוד לא נבחר מצב – עוקבים אחרי שינוי בהגדרת הטלפון.
  useEffect(() => {
    const mq = systemDark();
    const onChange = () => {
      if (!document.documentElement.dataset.theme) setThemeState(effective());
    };
    mq.addEventListener('change', onChange);
    return () => mq.removeEventListener('change', onChange);
  }, []);

  const toggle = () => {
    const next: Theme = theme === 'dark' ? 'light' : 'dark';
    apply(next);
    try { localStorage.setItem(KEY, next); } catch { /* אין אחסון – הבחירה תחזיק עד סגירת האפליקציה */ }
    setThemeState(next);
  };

  return [theme, toggle];
}
