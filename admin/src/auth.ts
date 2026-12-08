import { pbClearSession, pbEmail, pbRole, pbToken, pbUid } from './pb';

// Сессия консоли: либо суперпользователь (role='super'), либо сотрудник
// с ролью из users (super_admin/administrator/moderator/org_admin/org_member).
export type UserRole = 'super' | 'super_admin' | 'administrator' | 'moderator' | 'org_admin' | 'org_member';

export interface Admin {
  email: string;
  role: UserRole;
  uid: string;
  /** Полномочия модераторской службы (всё, кроме «только супер»). */
  isStaff: boolean;
  /** Сотрудник организации. */
  isOrg: boolean;
}

const ROLE_LABELS: Record<UserRole, string> = {
  super: 'Суперпользователь',
  super_admin: 'Супер-админ',
  administrator: 'Администратор',
  moderator: 'Модератор',
  org_admin: 'Начальник организации',
  org_member: 'Сотрудник организации',
};

export function roleLabel(role: UserRole): string {
  return ROLE_LABELS[role] ?? role;
}

export function currentAdmin(): Admin | null {
  const email = pbEmail();
  const token = pbToken();
  if (!email || !token) return null;
  const role = pbRole() as UserRole;
  return {
    email,
    role,
    uid: pbUid(),
    isStaff: role === 'super' || role === 'super_admin' || role === 'administrator' || role === 'moderator',
    isOrg: role === 'org_admin' || role === 'org_member',
  };
}

export function signOut() {
  pbClearSession();
}
