import { pb, pbUid, pbUpdate, pbSetMustChange } from '../pb';
import { esc } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';
import { currentAdmin, roleLabel } from '../auth';

// Профиль сотрудника организации: контакты заполняет сам, пароль меняет тут же.
interface Me {
  id: string;
  email: string;
  name: string;
  role: string;
  can_publish: boolean;
  can_withdraw: boolean;
  can_delete_posts: boolean;
  is_active: boolean;
  must_change_password: boolean;
  profile_completed: boolean;
  phone: string;
  position: string;
  contact_note: string;
  expand?: { organization?: { name: string } };
}

export async function renderProfile(el: HTMLElement) {
  el.innerHTML = `<h2>Мой профиль</h2><div class="skel skel-row"></div>`;
  const me = await pb<Me>(`/api/collections/users/records/${pbUid()}?expand=organization`);
  const admin = currentAdmin();

  el.innerHTML = `
    <h2>Мой профиль</h2>
    ${me.must_change_password ? `<div class="note">${icon('warning', 16)} Начальник или администратор сбросил ваш пароль — задайте новый, чтобы продолжить работу.</div>` : ''}
    <div class="grid2" style="align-items:start">
      <div class="card">
        <h3>Учётная запись</h3>
        <dl class="pv-dl">
          <dt>Почта</dt><dd>${esc(me.email)}</dd>
          <dt>ФИО</dt><dd>${esc(me.name || '—')}</dd>
          <dt>Роль</dt><dd>${esc(roleLabel(admin?.role as never ?? me.role as never))}</dd>
          <dt>Организация</dt><dd>${esc(me.expand?.organization?.name ?? '—')}</dd>
          <dt>Права</dt><dd>${
            [me.can_publish && 'публикация', me.can_withdraw && 'снятие', me.can_delete_posts && 'удаление']
              .filter(Boolean)
              .join(', ') || 'только черновики и отправка на модерацию'
          }</dd>
          <dt>Статус</dt><dd>${me.is_active ? 'активен' : 'деактивирован'}</dd>
        </dl>
      </div>
      <div class="card">
        <h3>Контакты</h3>
        <form id="pf" class="form">
          <label>Должность<input id="pr-pos" value="${esc(me.position ?? '')}" placeholder="Например: менеджер по партнёрствам" /></label>
          <label>Телефон<input id="pr-phone" value="${esc(me.phone ?? '')}" placeholder="+7 …" /></label>
          <label>Заметка для коллег<textarea id="pr-note" rows="2">${esc(me.contact_note ?? '')}</textarea></label>
          <button class="btn btn-primary auto" type="submit">${icon('check', 16)} Сохранить контакты</button>
        </form>
      </div>
      <div class="card">
        <h3>Смена пароля</h3>
        <form id="pw" class="form">
          <label>Текущий пароль<input id="pw-old" type="password" required autocomplete="current-password" /></label>
          <label>Новый пароль<input id="pw-new" type="password" required minlength="8" autocomplete="new-password" /></label>
          <button class="btn btn-primary auto" type="submit">${icon('check', 16)} Сменить пароль</button>
        </form>
        <div id="pw-err" class="error"></div>
      </div>
    </div>`;

  (document.getElementById('pf') as HTMLFormElement).onsubmit = async (e) => {
    e.preventDefault();
    try {
      await fetchUpdateContacts(me.id);
      toast('Контакты сохранены');
    } catch (err) {
      toast((err as Error).message, 'error');
    }
  };
  async function fetchUpdateContacts(id: string) {
    await pbUpdate('users', id, {
      position: (document.getElementById('pr-pos') as HTMLInputElement).value.trim(),
      phone: (document.getElementById('pr-phone') as HTMLInputElement).value.trim(),
      contact_note: (document.getElementById('pr-note') as HTMLTextAreaElement).value,
      profile_completed: true,
    });
  }

  (document.getElementById('pw') as HTMLFormElement).onsubmit = async (e) => {
    e.preventDefault();
    const err = document.getElementById('pw-err')!;
    err.textContent = '';
    const oldPw = (document.getElementById('pw-old') as HTMLInputElement).value;
    const newPw = (document.getElementById('pw-new') as HTMLInputElement).value;
    try {
      await pb(`/api/collections/users/records/${me.id}`, {
        method: 'PATCH',
        body: { oldPassword: oldPw, password: newPw, passwordConfirm: newPw },
      });
      pbSetMustChange(false);
      toast('Пароль изменён');
      (document.getElementById('pw-old') as HTMLInputElement).value = '';
      (document.getElementById('pw-new') as HTMLInputElement).value = '';
      await renderProfile(el);
    } catch (err2) {
      err.textContent = (err2 as Error).message;
    }
  };
}
