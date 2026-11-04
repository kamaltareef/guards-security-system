export type DraftPhoto = { blob: Blob; url: string; w: number; h: number };

const MAX_SIDE = 1280;
const QUALITIES = [0.7, 0.55, 0.4];
// כל תמונה נשמרת כמסמך ב-Firestore, שמוגבל ל-1MB (ראו reportPhotos ב-firestore.rules).
const MAX_BYTES = 900 * 1024;

const toJpeg = (c: HTMLCanvasElement, q: number) =>
  new Promise<Blob | null>((resolve) => c.toBlob(resolve, 'image/jpeg', q));

/** דחיסה בטלפון לפני העלאה (כמו compress באב-טיפוס, אבל ל-Blob ולא ל-dataURL). */
export function compressPhoto(file: File): Promise<DraftPhoto> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    const src = URL.createObjectURL(file);
    img.onload = async () => {
      const s = Math.min(1, MAX_SIDE / Math.max(img.width, img.height));
      const c = document.createElement('canvas');
      c.width = Math.round(img.width * s);
      c.height = Math.round(img.height * s);
      c.getContext('2d')!.drawImage(img, 0, 0, c.width, c.height);
      URL.revokeObjectURL(src);
      for (const q of QUALITIES) {
        const blob = await toJpeg(c, q);
        if (!blob) break;
        if (blob.size <= MAX_BYTES) return resolve({ blob, url: URL.createObjectURL(blob), w: c.width, h: c.height });
      }
      reject(new Error('compress failed'));
    };
    img.onerror = () => {
      URL.revokeObjectURL(src);
      reject(new Error('bad image'));
    };
    img.src = src;
  });
}
