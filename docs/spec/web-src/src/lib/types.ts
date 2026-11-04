import type { Timestamp } from 'firebase/firestore';

export type Role = 'guard' | 'officer';

export const ROLE_NAMES: Record<Role, string> = { guard: 'שומר', officer: 'קב"ט' };

/** users/{uid} */
export type Profile = {
  uid: string;
  name: string;
  role: Role;
  active: boolean;
};

export type AuditAction = 'user.create' | 'user.update' | 'user.deactivate' | 'user.activate';

/** audit/{id} */
export type AuditEntry = {
  id: string;
  action: AuditAction;
  actorName: string;
  targetName: string;
  at: Timestamp | null;
};
