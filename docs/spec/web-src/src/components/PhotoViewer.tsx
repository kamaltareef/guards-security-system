import { useEffect } from 'react';

/** תמונה מוגדלת על כל המסך. לחיצה או Escape סוגרים. */
export function PhotoViewer({ src, onClose }: { src: string | null; onClose: () => void }) {
  useEffect(() => {
    if (!src) return;
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [src, onClose]);

  return (
    <div className={`big-photo${src ? ' open' : ''}`} onClick={onClose}>
      {src && <img src={src} alt="תמונה מוגדלת" />}
    </div>
  );
}
