import type { CSSProperties } from 'react';
import type { Layer, MapPoint, SubLayer } from './types';

/** תתי-השכבה שיש להן נקודות, לפי הבחירות בבורר (group אחד = בחירה אחת). */
function subGroups(layer: Layer, points: MapPoint[]) {
  const groups = new Map<string, SubLayer[]>();
  for (const s of layer.subs ?? []) {
    if (!points.some((p) => p.subId === s.id)) continue;
    const key = s.group ?? s.name;
    groups.set(key, [...(groups.get(key) ?? []), s]);
  }
  return [...groups.entries()];
}

/** מחליף הסתרה של קבוצת תתי-שכבה. */
export function toggleHidden(hidden: Set<string>, subs: SubLayer[]) {
  const next = new Set(hidden);
  const hide = !subs.some((s) => hidden.has(s.id));
  subs.forEach((s) => (hide ? next.add(s.id) : next.delete(s.id)));
  return next;
}

/** מציג שכבה מחדש שלמה: מוריד את ההסתרה של תתי-השכבה שלה. */
export const showWhole = (hidden: Set<string>, layer: Layer | undefined) =>
  new Set([...hidden].filter((id) => !layer?.subs?.some((s) => s.id === id)));

/** שורת הצ'יפים של תתי-השכבה. לא מוצגת כשיש פחות משתי בחירות. points – הנקודות שבתצוגה הנוכחית. */
export function SubChips({ layer, points, hidden, onToggle, className = '', title }: {
  layer: Layer;
  points: MapPoint[];
  hidden: Set<string>;
  onToggle: (subs: SubLayer[]) => void;
  className?: string;
  title?: string;
}) {
  const groups = subGroups(layer, points);
  if (groups.length < 2) return null;
  return (
    <>
      {title && <h3 className="filter-title">{title}</h3>}
      <div className={`chips subs ${className}`} role="group" aria-label={`תתי-שכבה של ${layer.name}`}>
        {groups.map(([name, subs]) => (
          <button key={name} className="chip" aria-pressed={!subs.some((s) => hidden.has(s.id))} onClick={() => onToggle(subs)}>
            {subs.map((s) => (
              <span key={s.id} className={s.fill ? 'dot ring' : 'dot'} style={{ '--c': s.color ?? layer.color, '--fill': s.fill } as CSSProperties} />
            ))}
            {name}<span className="count">{points.filter((p) => subs.some((s) => s.id === p.subId)).length}</span>
          </button>
        ))}
      </div>
    </>
  );
}
