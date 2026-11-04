import { useEffect, useState, type CSSProperties, type ReactNode } from 'react';
import { ErrorBoundary } from '../components/ErrorBoundary';
import { RecordsView } from '../features/admin/RecordsView';
import { UsersView } from '../features/admin/UsersView';
import { signOutAndClear } from '../features/auth/session';
import { ChecklistView } from '../features/checklist/ChecklistView';
import { LogView } from '../features/log/LogView';
import { MapView } from '../features/map/MapView';
import { flushOutbox, useOutbox } from '../features/reports/outbox';
import { ReportView, type ReportPreset } from '../features/reports/ReportView';
import { useOnline } from '../lib/online';
import { ROLE_NAMES, type Profile } from '../lib/types';
import { PwaControls } from './PwaControls';
import { ThemeToggle } from './ThemeToggle';

type TabId = 'map' | 'report' | 'log' | 'checklist' | 'records' | 'users';

const ICON_PROPS = { viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 1.8, strokeLinecap: 'round', strokeLinejoin: 'round' } as const;

const TABS: { id: TabId; label: string; icon: ReactNode; officerOnly?: boolean }[] = [
  { id: 'map', label: 'מפה', icon: <svg {...ICON_PROPS}><path d="M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2z" /><path d="M9 4v14M15 6v14" /></svg> },
  { id: 'report', label: 'דיווח', icon: <svg {...ICON_PROPS}><rect x="4" y="3" width="16" height="18" rx="2" /><path d="M12 8v8M8 12h8" /></svg> },
  { id: 'log', label: 'יומן משמרת', icon: <svg {...ICON_PROPS}><path d="M8 6h12M8 12h12M8 18h12" /><circle cx="4" cy="6" r="1" /><circle cx="4" cy="12" r="1" /><circle cx="4" cy="18" r="1" /></svg> },
  { id: 'checklist', label: "צ'ק ליסט", icon: <svg {...ICON_PROPS}><rect x="5" y="4" width="14" height="17" rx="2" /><path d="M9 4V3h6v1M9 12.5l2 2 4-4" /></svg> },
  { id: 'records', label: 'שכבות', officerOnly: true, icon: <svg {...ICON_PROPS}><path d="M12 3l9 5-9 5-9-5z" /><path d="M3 13l9 5 9-5" /></svg> },
  { id: 'users', label: 'שומרים', officerOnly: true, icon: <svg {...ICON_PROPS}><circle cx="9" cy="8" r="3.5" /><path d="M2.5 20c.5-3.5 3.2-5.5 6.5-5.5s6 2 6.5 5.5M16 4.6a3.5 3.5 0 0 1 0 6.8M18 14.8c2 .7 3.2 2.5 3.5 5.2" /></svg> },
];

export function Shell({ profile }: { profile: Profile }) {
  const tabs = TABS.filter((t) => !t.officerOnly || profile.role === 'officer');
  const [tab, setTab] = useState<TabId>('map');
  const [reportPreset, setReportPreset] = useState<ReportPreset>();
  const online = useOnline();
  const waiting = useOutbox().filter((e) => e.guardUid === profile.uid).length;

  // שליחת דיווחים שממתינים בטלפון: בפתיחה, כשחוזרת קליטה, כשחוזרים לאפליקציה, וכל דקה.
  useEffect(() => {
    const flush = () => void flushOutbox(profile);
    const onVisible = () => document.visibilityState === 'visible' && flush();
    flush();
    window.addEventListener('online', flush);
    document.addEventListener('visibilitychange', onVisible);
    const timer = setInterval(flush, 60_000);
    return () => {
      window.removeEventListener('online', flush);
      document.removeEventListener('visibilitychange', onVisible);
      clearInterval(timer);
    };
  }, [profile]);

  const logout = () => {
    if (waiting && !window.confirm(`יש ${waiting === 1 ? 'דיווח אחד' : `${waiting} דיווחים`} עם תמונות שעוד לא נשלחו. יציאה תמחק אותם מהטלפון. לצאת בכל זאת?`)) return;
    void signOutAndClear();
  };
  const openReport = (type: ReportPreset['type']) => {
    setReportPreset({ type, n: Date.now() });
    setTab('report');
  };

  const views: Record<TabId, ReactNode> = {
    map: <MapView active={tab === 'map'} />,
    report: <ReportView profile={profile} preset={reportPreset} />,
    log: <LogView profile={profile} />,
    checklist: <ChecklistView profile={profile} onReport={openReport} />,
    records: profile.role === 'officer' ? <RecordsView me={profile} /> : null,
    users: profile.role === 'officer' ? <UsersView me={profile} /> : null,
  };

  return (
    <div id="app">
      <header className="top">
        <div className="brand">
          <div className="brand-mark" />
          <div><h1>בית האריזה</h1><small>{profile.name}, {ROLE_NAMES[profile.role]}{online ? '' : ' · אין קליטה'}</small></div>
        </div>
        <PwaControls />
        <ThemeToggle />
        <button className="ghost" onClick={logout}>יציאה</button>
      </header>
      <main>
        {tabs.map((t) => (
          <section key={t.id} className={`view${tab === t.id ? ' active' : ''}`}><ErrorBoundary>{views[t.id]}</ErrorBoundary></section>
        ))}
      </main>
      <nav className="tabs" role="tablist" style={{ '--n': tabs.length } as CSSProperties}>
        {tabs.map((t) => (
          <button key={t.id} role="tab" aria-selected={tab === t.id} onClick={() => setTab(t.id)}>
            {t.icon}{t.label}
          </button>
        ))}
      </nav>
    </div>
  );
}
