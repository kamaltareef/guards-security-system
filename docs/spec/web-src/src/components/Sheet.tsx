import { useEffect, type ReactNode } from 'react';

/** חלונית תחתונה, כמו כרטיס הנקודה באב-טיפוס. */
export function Sheet({ open, onClose, children }: { open: boolean; onClose: () => void; children: ReactNode }) {
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open, onClose]);

  return (
    <>
      <div className={`backdrop${open ? ' open' : ''}`} onClick={onClose} />
      <div className={`sheet${open ? ' open' : ''}`} role="dialog" aria-modal="true" inert={!open}>
        <div className="grab" />
        {children}
      </div>
    </>
  );
}
