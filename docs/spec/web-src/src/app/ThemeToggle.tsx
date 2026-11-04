import { useTheme } from '../lib/theme';

const ICON = { viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 1.8, strokeLinecap: 'round', strokeLinejoin: 'round' } as const;

/** כפתור בכותרת: במצב כהה מציג שמש (מעבר לבהיר), במצב בהיר – ירח. */
export function ThemeToggle() {
  const [theme, toggle] = useTheme();
  const toLight = theme === 'dark';
  return (
    <button className="ghost icon-btn" onClick={toggle} aria-label={toLight ? 'מעבר למצב בהיר' : 'מעבר למצב כהה'}
      title={toLight ? 'מצב בהיר' : 'מצב כהה'}>
      {toLight ? (
        <svg {...ICON}><circle cx="12" cy="12" r="4" /><path d="M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4L6 18M18 6l1.4-1.4" /></svg>
      ) : (
        <svg {...ICON}><path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z" /></svg>
      )}
    </button>
  );
}
