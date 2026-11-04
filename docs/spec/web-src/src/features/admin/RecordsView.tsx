import { useCallback, useMemo, useState, type CSSProperties } from 'react';
import { Pin } from '../../components/icons';
import { Sheet } from '../../components/Sheet';
import { toast } from '../../components/Toast';
import type { Profile } from '../../lib/types';
import { deletePoint, markerOf, savePoint, useMapData } from '../map/data';
import { showWhole, SubChips, toggleHidden } from '../map/SubChips';
import type { Layer, MapData, MapPoint } from '../map/types';
import { emptyDraft, draftFromPoint, PointForm, validateDraft, type PointDraft } from './PointForm';
import { PlaceOnMap } from './PlaceOnMap';

type Editing = { layer: Layer; point: MapPoint | null; draft: PointDraft; step: 'form' | 'place' };

const byName = (a: MapPoint, b: MapPoint) => a.name.localeCompare(b.name, 'he', { numeric: true });
const OTHER = 'ללא תת-שכבה';

/** קב"ט: כל מה שיש בכל שכבה. הוספה: טופס, ואז מיקום ידני במפה. */
export function RecordsView({ me }: { me: Profile }) {
  const data = useMapData();
  if (data === null) return <div className="scroll"><div className="empty">טוען…</div></div>;
  if (data === 'error') return <div className="scroll"><div className="empty">לא הצלחנו לטעון את הרשומות.</div></div>;
  if (data === 'missing') return <div className="scroll"><div className="empty">המפה עוד לא נטענה למערכת.</div></div>;
  return <Records data={data} me={me} />;
}

function Records({ data, me }: { data: MapData; me: Profile }) {
  const { areas, layers, points } = data;
  const [areaFilter, setAreaFilter] = useState<string | null>(null);
  // ריק = כל השכבות. אפשר לבחור כמה.
  const [layerFilter, setLayerFilter] = useState<Set<string>>(() => new Set());
  const [hiddenSubs, setHiddenSubs] = useState<Set<string>>(() => new Set());
  const [editing, setEditing] = useState<Editing | null>(null);
  const [sheetOpen, setSheetOpen] = useState(false);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const closeSheet = useCallback(() => setSheetOpen(false), []);

  const visible = useMemo(
    () => (areaFilter ? points.filter((p) => p.areaId === areaFilter) : points),
    [points, areaFilter],
  );
  const shownLayers = layerFilter.size ? layers.filter((l) => layerFilter.has(l.id)) : layers;
  const toggleLayer = (l: Layer) => {
    setLayerFilter((f) => {
      const next = new Set(f);
      if (!next.delete(l.id)) next.add(l.id);
      return next;
    });
    setHiddenSubs((h) => showWhole(h, l));
  };
  const areaName = (id: string) => areas.find((a) => a.id === id)?.name ?? '';

  const open = (layer: Layer, point: MapPoint | null) => {
    setErr('');
    setEditing({ layer, point, draft: point ? draftFromPoint(point, layer) : emptyDraft(layer, areaFilter), step: 'form' });
    setSheetOpen(true);
  };

  async function save(x: number, y: number) {
    if (!editing) return;
    setErr('');
    setBusy(true);
    try {
      const result = await savePoint(me, editing.point?.id ?? null, editing.layer.id, editing.draft, x, y);
      toast(result === 'queued' ? 'אין קליטה. יישמר כשתחזור' : `"${editing.draft.name.trim()}" נשמר`);
      setEditing(null);
      setSheetOpen(false);
    } catch {
      setErr('לא הצלחנו לשמור. נסו שוב.');
    }
    setBusy(false);
  }

  const toPlace = () => {
    if (!editing) return;
    const problem = validateDraft(editing.draft, editing.layer);
    if (problem) return setErr(problem);
    setErr('');
    setSheetOpen(false);
    setEditing({ ...editing, step: 'place' });
  };

  const saveWithoutMove = () => {
    const p = editing?.point;
    if (!editing || !p) return;
    const problem = validateDraft(editing.draft, editing.layer);
    if (problem) return setErr(problem);
    // במערך אחר המיקום הישן לא נכון – חייבים למקם מחדש.
    if (editing.draft.areaId !== p.areaId) return toPlace();
    void save(p.x, p.y);
  };

  async function remove() {
    const p = editing?.point;
    if (!p) return;
    setBusy(true);
    try {
      const result = await deletePoint(p.id);
      toast(result === 'queued' ? 'אין קליטה. יימחק כשתחזור' : `"${p.name}" נמחק`);
      setEditing(null);
      setSheetOpen(false);
    } catch {
      setErr('לא הצלחנו למחוק. נסו שוב.');
    }
    setBusy(false);
  }

  const row = (l: Layer, p: MapPoint) => (
    <button key={p.id} className="entry" onClick={() => open(l, p)}>
      <Pin {...markerOf(l, p)} />
      <div className="entry-main">
        <div className="entry-top"><b>{p.name}</b></div>
        <p>{areaName(p.areaId)}{p.desc ? ` · ${p.desc}` : ''}</p>
        {p.status === 'demo' && <div className="tags"><span className="tag">לדוגמה</span></div>}
      </div>
    </button>
  );

  if (editing?.step === 'place') {
    return (
      <PlaceOnMap
        data={data}
        layer={editing.layer}
        draft={editing.draft}
        point={editing.point}
        busy={busy}
        err={err}
        onBack={() => { setErr(''); setEditing({ ...editing, step: 'form' }); setSheetOpen(true); }}
        onSave={(x, y) => void save(x, y)}
      />
    );
  }

  return (
    <div className="scroll">
      <h2 className="section-title">שכבות</h2>
      <p className="lead">כל מה שיש בכל שכבה. מה שמוסיפים כאן מופיע מיד במפה אצל כולם.</p>

      <h3 className="filter-title">מערכים</h3>
      <div className="chips wrap" role="group" aria-label="סינון לפי מערך">
        <button className="chip" aria-pressed={!areaFilter} onClick={() => setAreaFilter(null)}>כל האתר</button>
        {areas.map((a) => (
          <button key={a.id} className="chip" aria-pressed={areaFilter === a.id} onClick={() => setAreaFilter(a.id)}>{a.name}</button>
        ))}
      </div>

      <h3 className="filter-title">שכבות</h3>
      <div className="chips wrap" role="group" aria-label="סינון לפי שכבה">
        <button className="chip" aria-pressed={!layerFilter.size} onClick={() => { setLayerFilter(new Set()); setHiddenSubs(new Set()); }}>כל השכבות</button>
        {layers.map((l) => (
          <button key={l.id} className="chip" aria-pressed={layerFilter.has(l.id)} style={{ '--c': l.color } as CSSProperties} onClick={() => toggleLayer(l)}>
            <span className="dot" />{l.name}<span className="count">{visible.filter((p) => p.layerId === l.id).length}</span>
          </button>
        ))}
      </div>
      {layers.filter((l) => layerFilter.has(l.id)).map((l) => (
        <SubChips key={l.id} className="wrap" title={`תתי-שכבה: ${l.name}`} layer={l} points={visible.filter((p) => p.layerId === l.id)} hidden={hiddenSubs}
          onToggle={(subs) => setHiddenSubs((h) => toggleHidden(h, subs))} />
      ))}

      {shownLayers.map((l) => {
        const inLayer = visible
          .filter((p) => p.layerId === l.id && !(p.subId && hiddenSubs.has(p.subId)))
          .sort(byName);
        const subs = l.subs ?? [];
        const noSub = inLayer.filter((p) => !subs.some((s) => s.id === p.subId));
        return (
          <section key={l.id} className="records-layer">
            <div className="head-row">
              <h3 className="records-title"><Pin color={l.color} icon={l.icon} />{l.name} ({inLayer.length})</h3>
              <button className="ghost" onClick={() => open(l, null)}>+ הוספה</button>
            </div>
            {inLayer.length === 0 && <p className="panel-hint">אין עדיין רשומות{areaFilter ? ' במערך הזה' : ''}.</p>}
            {subs.map((s) => {
              const list = inLayer.filter((p) => p.subId === s.id);
              return list.length > 0 && (
                <div key={s.id}>
                  <div className="day">{s.name} ({list.length})</div>
                  {list.map((p) => row(l, p))}
                </div>
              );
            })}
            {noSub.length > 0 && subs.length > 0 && <div className="day">{OTHER} ({noSub.length})</div>}
            {noSub.map((p) => row(l, p))}
          </section>
        );
      })}

      <Sheet open={sheetOpen} onClose={closeSheet}>
        {editing && (
          <PointForm
            key={`${editing.point?.id ?? `new-${editing.layer.id}`}-${sheetOpen}`}
            layer={editing.layer}
            areas={areas}
            point={editing.point}
            draft={editing.draft}
            err={err}
            busy={busy}
            onChange={(draft) => setEditing((e) => (e ? { ...e, draft } : e))}
            onPlace={toPlace}
            onSave={saveWithoutMove}
            onDelete={() => void remove()}
          />
        )}
      </Sheet>
    </div>
  );
}
