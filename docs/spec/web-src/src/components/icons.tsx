import type { CSSProperties } from 'react';
// האייקונים של האב-טיפוס (prototype.html), כמו שהם.
export const ICONS: Record<string, string> = {
  bell:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><path d="M8 2a4 4 0 0 0-4 4v3l-1.5 2h11L12 9V6a4 4 0 0 0-4-4z"/><path d="M6.5 13a1.5 1.5 0 0 0 3 0"/></svg>',
  flame:'<svg viewBox="0 0 16 16" fill="#fff"><path d="M8 1.5c.5 2.5 3.5 3.8 3.5 7.5a3.5 3.5 0 0 1-7 0c0-2 1.2-3 1.8-4.2.4 1 .9 1.6 1.7 1.9C8.3 5.2 7.8 3.4 8 1.5z"/></svg>',
  ext:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="5" y="6" width="5.5" height="8.5" rx="1.5"/><path d="M7.7 6V3.5h3.8M6 3.5h3"/></svg>',
  gate:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"><path d="M2.5 14V3M13.5 14V3M2.5 5h11M2.5 9h11M6 5v9M10 5v9"/></svg>',
  exit:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M10 2.5h3.5v11H10M2.5 8h7.5M7 5l3 3-3 3"/></svg>',
  bolt:'<svg viewBox="0 0 16 16" fill="#fff"><path d="M9.5 1L3.5 9H8l-1 6 6-8.5H8.5z"/></svg>',
  cam:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="1.5" y="5" width="9" height="6.5" rx="1"/><path d="M10.5 7.5l4-2.2v6.4l-4-2.2"/></svg>',
  lock:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="7" width="10" height="7" rx="1.5"/><path d="M5.5 7V5a2.5 2.5 0 0 1 5 0v2"/></svg>',
  unlock:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="7" width="10" height="7" rx="1.5"/><path d="M5.5 7V5a2.5 2.5 0 0 1 4.9-.6"/></svg>',
  walk:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="2.8" r="1.3"/><path d="M6 14l2-4.5 2 2V14M8 9.5l.8-3.8L11.5 8M8.8 5.7L6 7v2"/></svg>',
  alert:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M8 2L1.5 13.5h13z"/><path d="M8 6.5v3.2M8 11.6v.1"/></svg>',
  // תוספות לצ'ק ליסט, באותו סגנון
  check:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 8.5l3 3 6-7"/></svg>',
  wrench:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10.5 2a3.2 3.2 0 0 0-3 4.3L2.5 11.3a1.4 1.4 0 0 0 2 2l5-5A3.2 3.2 0 0 0 14 5.5l-2 2-2-.5-.5-2 2-2a3.2 3.2 0 0 0-1-.9z"/></svg>',
  cart:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M2 3h2l1.5 7.5h7L14 5H4.5"/><circle cx="6" cy="13" r="1"/><circle cx="12" cy="13" r="1"/></svg>',
  cannon:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M3 14h6M6 14V9M4 10.5l7-5 1.5 2-7 5zM14 3v.1M12.5 1.8v.1M14.6 5.2v.1"/></svg>',
  magnet:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 2.5v6a4.5 4.5 0 0 0 9 0v-6h-3v6a1.5 1.5 0 0 1-3 0v-6zM3.5 5.5h3M9.5 5.5h3"/></svg>',
  laser:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 8h6" stroke-dasharray="1.5 2"/><rect x="1.5" y="5.5" width="3" height="5" rx=".8"/><rect x="11.5" y="5.5" width="3" height="5" rx=".8"/></svg>',
  task:'<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="2.5" width="10" height="11.5" rx="1.5"/><path d="M5.5 6h5M5.5 9h5M5.5 12h3" stroke-linecap="round"/></svg>'
};

/** סיכה צבעונית עם אייקון. מחרוזת HTML, כי Leaflet צריך כך את הסמנים. */
export function pinHTML(color: string, icon: string, extra = '', fill?: string): string {
  if (fill) return `<span class="pin ring ${extra}" style="--c:${color};--fill:${fill}"></span>`;
  return `<span class="pin ${extra}" style="--c:${color}">${ICONS[icon] ?? ''}</span>`;
}

/** אותה סיכה כקומפוננטה, לכרטיסים ולרשימות. */
export function Pin({ color, icon, fill }: { color: string; icon: string; fill?: string }) {
  if (fill) return <span className="pin ring" style={{ '--c': color, '--fill': fill } as CSSProperties} />;
  return <span className="pin" style={{ '--c': color } as CSSProperties} dangerouslySetInnerHTML={{ __html: ICONS[icon] ?? '' }} />;
}
