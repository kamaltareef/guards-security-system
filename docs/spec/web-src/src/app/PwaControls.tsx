import { useCallback, useState } from 'react';
import { Sheet } from '../components/Sheet';
import { applyUpdate, promptInstall, useInstallState, useNeedRefresh } from './pwa';

const isIOS = () =>
  /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

/** כפתורי "עדכון" (גרסה חדשה מוכנה) ו"התקנה" (הוספה למסך הבית) בכותרת. */
export function PwaControls() {
  const needRefresh = useNeedRefresh();
  const install = useInstallState();
  const [iosHelp, setIosHelp] = useState(false);
  const closeHelp = useCallback(() => setIosHelp(false), []);

  if (needRefresh) {
    return <button className="ghost" onClick={() => void applyUpdate()}>עדכון</button>;
  }
  if (install === 'installed' || (install !== 'prompt' && !isIOS())) return null;

  return (
    <>
      <button className="ghost" onClick={() => (install === 'prompt' ? promptInstall() : setIosHelp(true))}>התקנה</button>
      <Sheet open={iosHelp} onClose={closeHelp}>
        <h2 className="section-title">התקנה במסך הבית</h2>
        <p className="lead">באייפון ההתקנה נעשית מ-Safari:</p>
        <ol className="steps">
          <li>לוחצים על כפתור השיתוף (ריבוע עם חץ למעלה).</li>
          <li>בוחרים "הוסף למסך הבית".</li>
          <li>לוחצים "הוסף". האייקון יופיע במסך הבית.</li>
        </ol>
        <button className="primary" onClick={closeHelp}>הבנתי</button>
      </Sheet>
    </>
  );
}
