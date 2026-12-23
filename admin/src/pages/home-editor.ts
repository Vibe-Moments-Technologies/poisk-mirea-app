import { pbList, pbCreate, pbUpdate, pbDelete } from '../pb';
import { esc, skeletonTable } from '../ui';
import { icon } from '../icons';
import { toast, confirmDialog } from '../dialog';
import type { Block } from './home';

// Редактор блоков главной — только для суперадмина и главного модератора.
export async function renderHomeEditor(el: HTMLElement) {
  el.innerHTML = `<h2>Блоки главной</h2>${skeletonTable(4)}`;
  const blocks = await pbList<Block>('home_blocks', { sort: 'sort_order' });

  const paint = () => {
    el.innerHTML = `
      <div class="row-between"><h2>Блоки главной</h2>
        <button class="btn btn-primary auto" id="hb-new">${icon('plus', 16)} Добавить блок</button></div>
      <p class="muted">Блоки видны всем, если список ролей пуст; иначе — только указанным ролям. Ссылки начинаются с #/…</p>
      <table class="tbl"><thead><tr><th>Заголовок</th><th>Роли</th><th>Порядок</th><th>Активен</th><th></th></tr></thead><tbody>
        ${blocks.items
          .map(
            (b) => `<tr>
              <td><b>${esc(b.title)}</b><div class="muted">${esc((b.text ?? '').slice(0, 80))}</div></td>
              <td class="muted">${esc((b.roles ?? []).join(', ') || 'все')}</td>
              <td>${b.sort_order}</td>
              <td>${b.is_active ? 'да' : 'нет'}</td>
              <td><button class="iconbtn" data-hb-edit="${b.id}" title="Изменить">${icon('pencil', 16)}</button>
                  <button class="iconbtn danger" data-hb-del="${b.id}" title="Удалить">${icon('trash', 16)}</button></td>
            </tr>`,
          )
          .join('')}
      </tbody></table>
      <div id="hb-form"></div>`;
    document.getElementById('hb-new')!.onclick = () => edit(null);
    el.querySelectorAll<HTMLButtonElement>('[data-hb-edit]').forEach((b) => {
      b.onclick = () => edit(blocks.items.find((x) => x.id === b.dataset.hbEdit)!);
    });
    el.querySelectorAll<HTMLButtonElement>('[data-hb-del]').forEach((b) => {
      b.onclick = async () => {
        if (!(await confirmDialog({ title: 'Удалить блок?', message: 'Блок исчезнет у всех пользователей.', confirmText: 'Удалить', danger: true }))) return;
        await pbDelete('home_blocks', b.dataset.hbDel!);
        const i = blocks.items.findIndex((x) => x.id === b.dataset.hbDel);
        if (i >= 0) blocks.items.splice(i, 1);
        paint();
        toast('Блок удалён');
      };
    });
  };

  const edit = (b: Block | null) => {
    const host = document.getElementById('hb-form')!;
    host.innerHTML = `
      <div class="card invite">
        <h3>${b ? 'Изменить блок' : 'Новый блок'}</h3>
        <div class="grid2">
          <label>Заголовок<input id="hb-title" value="${esc(b?.title ?? '')}" /></label>
          <label>Иконка (имя)<input id="hb-icon" value="${esc(b?.icon ?? 'info')}" placeholder="info, calendar, eye…" /></label>
        </div>
        <label>Текст<textarea id="hb-text" rows="3">${esc(b?.text ?? '')}</textarea></label>
        <div class="grid2">
          <label>Ссылка<input id="hb-link" value="${esc(b?.link ?? '')}" placeholder="#/posts" /></label>
          <label>Порядок<input id="hb-order" type="number" value="${b?.sort_order ?? 100}" /></label>
        </div>
        <label>Роли (через запятую; пусто = всем)<input id="hb-roles" value="${esc((b?.roles ?? []).join(', '))}" placeholder="super_admin, org_admin" /></label>
        <label class="row-inline"><input id="hb-active" type="checkbox" ${b?.is_active !== false ? 'checked' : ''} /> Активен</label>
        <div class="row"><button class="btn btn-primary auto" id="hb-save">${icon('check', 16)} Сохранить</button>
          <button class="btn" id="hb-cancel">Отмена</button></div>
        <div id="hb-err" class="error"></div>
      </div>`;
    document.getElementById('hb-cancel')!.onclick = () => (host.innerHTML = '');
    document.getElementById('hb-save')!.onclick = async () => {
      const err = document.getElementById('hb-err')!;
      err.textContent = '';
      const title = (document.getElementById('hb-title') as HTMLInputElement).value.trim();
      if (!title) { err.textContent = 'Укажите заголовок.'; return; }
      const payload = {
        title,
        icon: (document.getElementById('hb-icon') as HTMLInputElement).value.trim() || 'info',
        text: (document.getElementById('hb-text') as HTMLTextAreaElement).value,
        link: (document.getElementById('hb-link') as HTMLInputElement).value.trim(),
        sort_order: +(document.getElementById('hb-order') as HTMLInputElement).value || 100,
        roles: (document.getElementById('hb-roles') as HTMLInputElement).value.split(',').map((s) => s.trim()).filter(Boolean),
        is_active: (document.getElementById('hb-active') as HTMLInputElement).checked,
      };
      try {
        if (b) {
          await pbUpdate('home_blocks', b.id, payload);
          Object.assign(b, payload);
        } else {
          const created = await pbCreate<Block>('home_blocks', payload);
          blocks.items.push(created);
        }
        paint();
        toast('Сохранено');
      } catch (e) {
        err.textContent = (e as Error).message;
      }
    };
  };
  paint();
}
