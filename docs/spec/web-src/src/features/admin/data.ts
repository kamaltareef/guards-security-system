import { useEffect, useState } from 'react';
import { collection, limit, onSnapshot, orderBy, query } from 'firebase/firestore';
import { db } from '../../lib/firebase';
import type { AuditEntry, Profile } from '../../lib/types';
import { toProfile } from '../auth/session';

/** null בזמן טעינה, 'error' אם אין גישה או רשת. */
export function useUsers(): Profile[] | null | 'error' {
  const [users, setUsers] = useState<Profile[] | null | 'error'>(null);
  useEffect(
    () => onSnapshot(
      query(collection(db, 'users'), orderBy('name')),
      (snap) => setUsers(snap.docs.map((d) => toProfile(d.id, d.data()))),
      () => setUsers('error'),
    ),
    [],
  );
  return users;
}

export function useAudit(max = 20): AuditEntry[] {
  const [entries, setEntries] = useState<AuditEntry[]>([]);
  useEffect(
    () => onSnapshot(
      query(collection(db, 'audit'), orderBy('at', 'desc'), limit(max)),
      (snap) => setEntries(snap.docs.map((d) => ({
        id: d.id,
        action: d.get('action'),
        actorName: d.get('actorName'),
        targetName: d.get('targetName'),
        at: d.get('at', { serverTimestamps: 'estimate' }),
      }))),
      () => setEntries([]),
    ),
    [max],
  );
  return entries;
}
