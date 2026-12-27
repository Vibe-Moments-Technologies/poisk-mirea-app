// PocketBase REST-клиент без SDK: один fetch-хелпер + токен сессии.
// Два вида входа: суперпользователь (полный доступ) и сотрудники
// (users с ролью: super_admin/administrator/moderator/org_admin/org_member).
// Справка: .agent-docs/database-guide.md
const BASE = ((import.meta.env.VITE_PB_URL as string | undefined) ?? 'https://vmt-mireacareer.l1ratch.ru').replace(/\/+$/, '');

const TOKEN_KEY = 'pb_token';
const EMAIL_KEY = 'pb_email';
const ROLE_KEY = 'pb_role'; // 'super' | user role
const UID_KEY = 'pb_uid';
const ORG_KEY = 'pb_org';
const MUSTPW_KEY = 'pb_mustpw';

export const pbBase = () => BASE;

// PocketBase's bearer token must not survive a browser restart. Store all
// console identity data in the tab session and migrate any older local copy.
function sessionItem(key: string): string | null {
  const active = sessionStorage.getItem(key);
  const legacy = localStorage.getItem(key);
  if (active !== null) {
    if (legacy !== null) localStorage.removeItem(key);
    return active;
  }
  if (legacy === null) return null;
  sessionStorage.setItem(key, legacy);
  localStorage.removeItem(key);
  return legacy;
}

export function pbToken(): string | null {
  return sessionItem(TOKEN_KEY);
}
export function pbEmail(): string | null {
  return sessionItem(EMAIL_KEY);
}
/** 'super' — суперпользователь, иначе роль из users. */
export function pbRole(): string {
  return sessionItem(ROLE_KEY) ?? 'super';
}
export function pbUid(): string {
  return sessionItem(UID_KEY) ?? '';
}
/** Организация сотрудника (пусто у модераторской службы). */
export function pbOrg(): string {
  return sessionItem(ORG_KEY) ?? '';
}
/** Нужно ли принудительно сменить пароль при первом входе. */
export function pbMustChange(): boolean {
  return sessionItem(MUSTPW_KEY) === '1';
}
export function pbSetMustChange(v: boolean) {
  if (v) sessionStorage.setItem(MUSTPW_KEY, '1');
  else sessionStorage.removeItem(MUSTPW_KEY);
  localStorage.removeItem(MUSTPW_KEY);
}
export function pbSetSession(token: string, email: string, role: string, uid = '', org = '', mustChange = false) {
  sessionStorage.setItem(TOKEN_KEY, token);
  sessionStorage.setItem(EMAIL_KEY, email);
  sessionStorage.setItem(ROLE_KEY, role);
  sessionStorage.setItem(UID_KEY, uid);
  sessionStorage.setItem(ORG_KEY, org);
  [TOKEN_KEY, EMAIL_KEY, ROLE_KEY, UID_KEY, ORG_KEY].forEach((k) => localStorage.removeItem(k));
  pbSetMustChange(mustChange);
}
export function pbClearSession() {
  [TOKEN_KEY, EMAIL_KEY, ROLE_KEY, UID_KEY, ORG_KEY, MUSTPW_KEY].forEach((k) => {
    sessionStorage.removeItem(k);
    localStorage.removeItem(k);
  });
}

/** Суперпользователь: полный доступ, как раньше. */
export async function pbLoginSuper(identity: string, password: string): Promise<void> {
  const r = await fetch(`${BASE}/api/collections/_superusers/auth-with-password`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ identity, password }),
  });
  const body = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(body.message ?? `Вход не выполнен (${r.status})`);
  pbSetSession(body.token, body.record?.email ?? identity, 'super', body.record?.id ?? '');
}

/** Сотрудник организации (users). Сервер сам отклонит деактивированных. */
export async function pbLoginUser(identity: string, password: string): Promise<void> {
  const r = await fetch(`${BASE}/api/collections/users/auth-with-password`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ identity, password }),
  });
  const body = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(body.message ?? `Вход не выполнен (${r.status})`);
  pbSetSession(
    body.token,
    body.record?.email ?? identity,
    body.record?.role ?? 'org_member',
    body.record?.id ?? '',
    body.record?.organization ?? '',
    body.record?.must_change_password === true,
  );
}

/** Пробует оба вида входа: сначала суперпользователь, затем сотрудник. */
export async function pbLogin(identity: string, password: string): Promise<void> {
  try {
    await pbLoginSuper(identity, password);
  } catch {
    await pbLoginUser(identity, password);
  }
}

interface PbOpts {
  method?: string;
  body?: unknown;
  form?: FormData;
}

export async function pb<T = unknown>(path: string, opts: PbOpts = {}): Promise<T> {
  const headers: Record<string, string> = {};
  const token = pbToken();
  if (token) headers.authorization = `Bearer ${token}`;
  let body: BodyInit | undefined;
  if (opts.form) {
    body = opts.form; // content-type ставит браузер сам (multipart)
  } else if (opts.body !== undefined) {
    headers['content-type'] = 'application/json';
    body = JSON.stringify(opts.body);
  }
  const r = await fetch(`${BASE}${path}`, { method: opts.method ?? 'GET', headers, body });
  if (r.status === 204) return undefined as T;
  const json = await r.json().catch(() => ({}));
  if (!r.ok) {
    // Протухший/отозванный токен (смена пароля, истечение) — сбрасываем сессию
    // и выкидываем на экран входа, иначе каждая страница молча сыплет
    // «Only superusers can perform this action».
    if ((r.status === 401 || r.status === 403) && token && !path.includes('/auth-with-password')) {
      pbClearSession();
      if (location.hash !== '') location.hash = '';
      else window.dispatchEvent(new HashChangeEvent('hashchange'));
      throw new Error('Вход больше не действует — войдите заново.');
    }
    const msg = json?.message || json?.data?.title?.code || `Ошибка ${r.status}`;
    throw new Error(typeof msg === 'string' ? msg : JSON.stringify(msg));
  }
  return json as T;
}

export interface PbList<T> {
  items: T[];
  totalItems: number;
  page: number;
  perPage: number;
  totalPages: number;
}

export function pbList<T>(collection: string, params: Record<string, string | number> = {}): Promise<PbList<T>> {
  const clean: Record<string, string> = {};
  for (const [k, v] of Object.entries(params)) clean[k] = String(v);
  const qs = new URLSearchParams({ perPage: '500', ...clean }).toString();
  return pb<PbList<T>>(`/api/collections/${collection}/records?${qs}`);
}

export const pbCreate = <T>(collection: string, body: unknown) =>
  pb<T>(`/api/collections/${collection}/records`, { method: 'POST', body: body instanceof FormData ? undefined : body, form: body instanceof FormData ? body : undefined });

export const pbUpdate = <T>(collection: string, id: string, body: unknown) =>
  pb<T>(`/api/collections/${collection}/records/${id}`, { method: 'PATCH', body: body instanceof FormData ? undefined : body, form: body instanceof FormData ? body : undefined });

export const pbDelete = (collection: string, id: string) =>
  pb(`/api/collections/${collection}/records/${id}`, { method: 'DELETE' });

// Файлы: в записи хранится имя файла, полный URL собирается здесь.
export function fileUrl(collection: string, recordId: string, filename: string | null | undefined): string | null {
  if (!filename) return null;
  return `${BASE}/api/files/${collection}/${recordId}/${encodeURIComponent(filename)}`;
}

// Даты PocketBase: "2026-10-15 09:00:00.000Z". Пустое поле = "" (не null).
export const pbDate = (d: Date) => d.toISOString().replace('T', ' ');
export const dayValue = (s: string | null | undefined) => (s ? s.slice(0, 10) : '');
export const fromDay = (v: string) => (v ? pbDate(new Date(`${v}T00:00:00Z`)) : '');
export const datetimeValue = (s: string | null | undefined) => {
  if (!s) return '';
  const d = new Date(s);
  const p = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`;
};
export const fromDatetime = (v: string) => (v ? pbDate(new Date(v)) : '');
