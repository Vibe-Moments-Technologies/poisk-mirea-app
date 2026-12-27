import { pbCreate, pbUpdate } from '../pb';
import { loadContentTypes, sectionTitles, type ContentType } from '../content-types';
import { esc } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';

export async function renderContentTypes(el: HTMLElement) {
  el.innerHTML = '<h2>Типы публикаций</h2><p>Загрузка…</p>';
  let rows = await loadContentTypes();
  let editing: ContentType | undefined;
  const paint = () => {
    el.innerHTML = `<div class="settings-page-head"><a class="settings-back" href="#/catalogs">${icon('left', 15)} Настройки приложения</a><div class="row-between"><div><span class="eyebrow">СТРУКТУРА КАТАЛОГА</span><h1>Типы публикаций</h1></div></div></div>
      <p class="muted">Тип определяет раздел приложения. Код и раздел сохраняются навсегда; название, порядок и видимость можно менять.</p>
      <form class="card" id="type-editor">
        <h3>${editing ? 'Изменить тип' : 'Добавить тип'}</h3>
        <label>Код<input name="code" required pattern="[a-z_]{2,40}" maxlength="40" value="${esc(editing?.code ?? '')}" ${editing ? 'readonly' : ''} placeholder="career_fair" /></label>
        <label>Название<input name="title" required maxlength="80" value="${esc(editing?.title ?? '')}" /></label>
        <label>Раздел<select name="section" ${editing ? 'disabled' : ''}>${Object.entries(sectionTitles).map(([code, title]) => `<option value="${code}" ${editing?.section === code ? 'selected' : ''}>${title}</option>`).join('')}</select></label>
        <label>Порядок<input name="sort_order" type="number" value="${editing?.sort_order ?? rows.length}" /></label>
        <label><input name="is_active" type="checkbox" ${editing?.is_active !== false ? 'checked' : ''} /> Доступен для новых публикаций</label>
        <button class="btn btn-primary" type="submit">Сохранить</button>
        ${editing ? '<button class="btn" id="type-cancel" type="button">Отмена</button>' : ''}
      </form>
      <table class="tbl"><thead><tr><th>Название</th><th>Код</th><th>Раздел</th><th>Порядок</th><th>Активен</th><th></th></tr></thead><tbody>
        ${rows.map(row => `<tr><td>${esc(row.title)}</td><td>${esc(row.code)}</td><td>${esc(sectionTitles[row.section])}</td><td>${row.sort_order}</td><td>${row.is_active ? 'Да' : 'Нет'}</td><td><button class="btn" data-edit="${row.id}">Изменить</button></td></tr>`).join('')}
      </tbody></table>`;
    el.querySelectorAll<HTMLButtonElement>('[data-edit]').forEach(button => button.onclick = () => {
      editing = rows.find(row => row.id === button.dataset.edit); paint();
    });
    el.querySelector<HTMLButtonElement>('#type-cancel')?.addEventListener('click', () => { editing = undefined; paint(); });
    el.querySelector<HTMLFormElement>('#type-editor')!.onsubmit = async event => {
      event.preventDefault();
      const form = event.currentTarget as HTMLFormElement;
      const button = form.querySelector<HTMLButtonElement>('[type=submit]')!;
      const data = new FormData(form);
      const body = {
        title: String(data.get('title') ?? '').trim(),
        sort_order: Number(data.get('sort_order') ?? 0),
        is_active: data.has('is_active'),
      };
      button.disabled = true;
      try {
        if (editing) await pbUpdate('content_types', editing.id, body);
        else await pbCreate('content_types', {...body, code: String(data.get('code')), section: String(data.get('section'))});
        rows = await loadContentTypes(); editing = undefined; paint(); toast('Тип сохранён');
      } catch (error) { button.disabled = false; toast((error as Error).message, 'error'); }
    };
  };
  paint();
}
