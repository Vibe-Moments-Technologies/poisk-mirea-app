import { pbList, pbCreate, pbUpdate, pbOrg } from '../pb';
import { esc, skeletonTable } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';
import { currentAdmin } from '../auth';

interface Member {
  id: string;
  email: string;
  name: string;
  role: string;
  organization: string;
  is_active: boolean;
  can_publish: boolean;
  can_withdraw: boolean;
  can_delete_posts: boolean;
  must_change_password: boolean;
  profile_completed: boolean;
  expand?: { organization?: { name: string } };
}

// Учётные записи организаций: начальник ведёт своих сотрудников, ответственный —
// людей любой организации. Роль/организацию меняет только ответственный.
// embedded=true — рендер внутри вкладки раздела «Организация» (без своего заголовка).
export async function renderMembers(el: HTMLElement, embedded = false, forcedOrg = '') {
  const me = currentAdmin();
  if (!me) return;
  const isChief = me.role === 'org_admin';
  const myOrg = forcedOrg || pbOrg();
  el.innerHTML = `${embedded ? '' : '<h2>Сотрудники</h2>'}${skeletonTable(4)}`;

  const [users, orgs] = await Promise.all([
    pbList<Member>('users', { expand: 'organization', sort: 'name' }),
    pbList<{ id: string; name: string; type: string }>('organizations', { sort: 'name' }),
  ]);
  let orgFilter = myOrg;
  let showAdd = false;
  const orgName = (id: string) => orgs.items.find((o) => o.id === id)?.name ?? '—';

  const paint = () => {
    const rows = users.items.filter((u) => !orgFilter || u.organization === orgFilter);
    el.innerHTML = `
      <div class="row-between">
        ${embedded ? '' : '<h2>Сотрудники</h2>'}
        <span class="muted">${rows.length} записей</span>
        <button class="btn btn-primary auto" id="mn-toggle">${icon('plus', 16)} ${showAdd ? 'Скрыть форму' : 'Добавить сотрудника'}</button>
      </div>
      ${
        isChief || forcedOrg
          ? ''
          : `<div class="filterbar"><select id="mo"><option value="">Все организации</option>${orgs.items
              .map((o) => `<option value="${o.id}" ${orgFilter === o.id ? 'selected' : ''}>${esc(o.name)}</option>`)
              .join('')}</select></div>`
      }
      <table class="tbl">
        <thead><tr><th>Сотрудник</th>${isChief ? '' : '<th>Организация</th>'}<th>Роль</th><th>Публикация</th><th>Снятие</th><th>Удаление</th><th>Активен</th></tr></thead>
        <tbody>
          ${rows
            .map(
              (u) => `<tr data-id="${u.id}">
            <td><b>${esc(u.name || '—')}</b><div class="muted">${esc(u.email)}</div>
              ${u.must_change_password ? '<span class="hint">требуется смена пароля</span>' : ''}
              ${u.id === me.uid ? '<span class="hint">это вы</span>' : ''}</td>
            ${isChief ? '' : `<td>${esc(orgName(u.organization))}</td>`}
            <td class="muted">${esc(ROLE_RU[u.role] ?? u.role)}</td>
            ${['can_publish', 'can_withdraw', 'can_delete_posts']
              .map(
                (k) => `<td><input type="checkbox" data-flag="${k}" data-id="${u.id}" ${u[k as keyof Member] ? 'checked' : ''} ${u.id === me.uid ? 'disabled' : ''} /></td>`,
              )
              .join('')}
            <td><input type="checkbox" data-active="${u.id}" ${u.is_active ? 'checked' : ''} ${u.id === me.uid ? 'disabled title="Нельзя деактивировать себя"' : ''} /></td>
          </tr>`,
            )
            .join('')}
        </tbody>
      </table>
      ${showAdd ? `<div class="card invite" style="margin-top:16px">
        <h3>Новый сотрудник</h3>
        <div class="grid2">
          <label>ФИО<input id="mn-name" placeholder="Иванов Иван" /></label>
          <label>Почта<input id="mn-email" type="email" placeholder="user@company.ru" /></label>
        </div>
        <div class="grid2">
          ${isChief ? '' : `<label>Роль<select id="mn-role"><option value="org_member">Сотрудник</option><option value="org_admin">Начальник организации</option></select></label>
          <label>Организация<select id="mn-org">${orgs.items
            .map((o) => `<option value="${o.id}">${esc(o.name)}</option>`)
            .join('')}</select></label>`}
          <label>Временный пароль<input id="mn-pass" type="password" placeholder="Минимум 8 символов" /></label>
        </div>
        <span class="hint">Сотрудник войдёт по почте и временному паролю; при первом входе консоль попросит сменить его на постоянный.</span>
        <button class="btn btn-primary auto" id="mn-add">${icon('plus', 16)} Создать</button>
        <div id="mn-err" class="error"></div>
      </div>` : ''}`;

    document.getElementById('mn-toggle')!.onclick = () => {
      showAdd = !showAdd;
      paint();
    };
    el.querySelectorAll<HTMLInputElement>('[data-flag]').forEach((c) => {
      c.onchange = async () => {
        try {
          await pbUpdate('users', c.dataset.id!, { [c.dataset.flag!]: c.checked });
          toast('Права обновлены');
        } catch (e) {
          toast((e as Error).message, 'error');
          c.checked = !c.checked;
        }
      };
    });
    el.querySelectorAll<HTMLInputElement>('[data-active]').forEach((c) => {
      c.onchange = async () => {
        try {
          await pbUpdate('users', c.dataset.active!, { is_active: c.checked });
          toast(c.checked ? 'Сотрудник активирован' : 'Сотрудник деактивирован');
        } catch (e) {
          toast((e as Error).message, 'error');
          c.checked = !c.checked;
        }
      };
    });
    const of = document.getElementById('mo') as HTMLSelectElement | null;
    if (of)
      of.onchange = () => {
        orgFilter = of.value;
        paint();
      };
    document.getElementById('mn-add')?.addEventListener('click', async () => {
      const err = document.getElementById('mn-err')!;
      err.textContent = '';
      const email = (document.getElementById('mn-email') as HTMLInputElement).value.trim();
      const name = (document.getElementById('mn-name') as HTMLInputElement).value.trim();
      const password = (document.getElementById('mn-pass') as HTMLInputElement).value;
      if (!email || !name || password.length < 8) {
        err.textContent = 'Укажите имя, почту и пароль от 8 символов.';
        return;
      }
      const roleEl = document.getElementById('mn-role') as HTMLSelectElement | null;
      const orgEl = document.getElementById('mn-org') as HTMLSelectElement | null;
      try {
        await pbCreate('users', {
          email,
          name,
          password,
          passwordConfirm: password,
          role: roleEl?.value ?? 'org_member',
          organization: orgEl?.value ?? myOrg,
        });
        toast('Сотрудник создан');
        await renderMembers(el);
      } catch (e) {
        err.textContent = (e as Error).message;
      }
    });
  };

  paint();
}

const ROLE_RU: Record<string, string> = {
  super_admin: 'супер-админ',
  administrator: 'администратор',
  moderator: 'модератор',
  org_admin: 'начальник',
  org_member: 'сотрудник',
};
