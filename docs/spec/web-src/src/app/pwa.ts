import { useSyncExternalStore } from 'react';
import { registerSW } from 'virtual:pwa-register';

// רישום ה-Service Worker מיד בטעינה (גם במסך הכניסה), כדי שהאפליקציה תישמר בטלפון ותיפתח בלי קליטה.

let needRefresh = false;
const listeners = new Set<() => void>();

const updateSW = registerSW({
  onNeedRefresh() {
    needRefresh = true;
    listeners.forEach((l) => l());
  },
  // בדיקה לגרסה חדשה פעם בשעה, גם כשהאפליקציה פתוחה כל המשמרת.
  onRegisteredSW(_url, reg) {
    if (reg) setInterval(() => reg.update().catch(() => {}), 60 * 60 * 1000);
  },
});

/** true כשגרסה חדשה מוכנה (תיכנס בלחיצה על "עדכון" או בפתיחה הבאה). */
export function useNeedRefresh(): boolean {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => listeners.delete(l);
    },
    () => needRefresh,
  );
}

export const applyUpdate = () => updateSW(true);

// אירוע "אפשר להתקין" (אנדרואיד / כרום) מגיע פעם אחת ומוקדם – תופסים אותו כבר בטעינה.
type InstallPromptEvent = Event & { prompt: () => Promise<void> };
let installPrompt: InstallPromptEvent | null = null;
let installed = matchMedia('(display-mode: standalone)').matches || (navigator as { standalone?: boolean }).standalone === true;
const installListeners = new Set<() => void>();
const notifyInstall = () => installListeners.forEach((l) => l());

window.addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault();
  installPrompt = e as InstallPromptEvent;
  notifyInstall();
});
window.addEventListener('appinstalled', () => {
  installed = true;
  installPrompt = null;
  notifyInstall();
});

const subscribeInstall = (l: () => void) => {
  installListeners.add(l);
  return () => installListeners.delete(l);
};

/** 'prompt' – אפשר להציג את חלון ההתקנה של הדפדפן; 'installed' – כבר מותקן; null – הדפדפן לא מציע. */
export function useInstallState(): 'prompt' | 'installed' | null {
  return useSyncExternalStore(subscribeInstall, () => (installed ? 'installed' : installPrompt ? 'prompt' : null));
}

export function promptInstall() {
  void installPrompt?.prompt();
  installPrompt = null;
  notifyInstall();
}
