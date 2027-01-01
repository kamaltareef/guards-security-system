// קוד הקמה חדש (FR-54.22). מודפס רק כאן, ולא נשמר בשום קובץ. מנהל המערכת
// מעתיק אותו לקונסול של Firebase: האוסף setup, המסמך officer, השדה code.
import { randomInt } from 'node:crypto';

// בלי תווים שקל להתבלבל ביניהם: 0, 1, I ו-O. אותו מבנה כמו ב-firestore.rules.
const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const group = () => Array.from({ length: 4 }, () => chars[randomInt(chars.length)]).join('');
console.log([group(), group(), group(), group()].join('-'));
