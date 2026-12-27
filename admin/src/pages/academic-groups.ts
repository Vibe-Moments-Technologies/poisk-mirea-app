import { pbList, pbCreate, pbUpdate } from '../pb';
import { esc } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';

interface Group { id: string; name: string; institute_code: string; department: string; level_code: string; is_active: boolean }
interface Ref { code: string; title: string }

export async function renderAcademicGroups(el: HTMLElement) {
  el.innerHTML = '<h2>Учебные группы</h2><p>Загрузка справочника…</p>';
  try {
    const [result, institutes, levels] = await Promise.all([
      pbList<Group>('academic_groups', {sort: 'name'}),
      pbList<Ref>('institutes'), pbList<Ref>('levels'),
    ]);
    let rows = result.items;
    for (let page = 2; page <= result.totalPages; page++) {
      rows = rows.concat((await pbList<Group>('academic_groups', {sort: 'name', page})).items);
    }
    let editing: Group | undefined;
    const options = (refs: Ref[], selected?: string) => '<option value="">Выберите</option>' + refs.map(r =>
      `<option value="${esc(r.code)}" ${r.code === selected ? 'selected' : ''}>${esc(r.title)}</option>`).join('');
    const paint = () => {
      el.innerHTML = `<div class="settings-page-head"><a class="settings-back" href="#/catalogs">${icon('left', 15)} Настройки приложения</a><div class="row-between"><div><span class="eyebrow">ДАННЫЕ СТУДЕНТА</span><h1>Учебные группы</h1></div></div></div>
        <p class="muted">Группа определяет институт, кафедру и уровень. Курс и семестр приложение рассчитывает по году поступления с началом учебного года 1 сентября.</p>
        <form id="group-editor" class="card">
          <h3>${editing ? 'Изменить группу' : 'Добавить группу'}</h3>
          <label>Группа<input name="name" required maxlength="30" placeholder="БИСО-02-23" value="${esc(editing?.name ?? '')}" /></label>
          <label>Институт<select name="institute_code" required>${options(institutes.items, editing?.institute_code)}</select></label>
          <label>Кафедра<input name="department" required maxlength="160" value="${esc(editing?.department ?? '')}" /></label>
          <label>Уровень<select name="level_code" required>${options(levels.items, editing?.level_code)}</select></label>
          <label><input name="is_active" type="checkbox" ${editing?.is_active !== false ? 'checked' : ''} /> Активна</label>
          <button class="btn btn-primary" type="submit">Сохранить</button>
          ${editing ? '<button class="btn" type="button" id="group-cancel">Отмена</button>' : ''}
        </form>
        <label>Найти группу<input id="group-search" type="search" /></label>
        <table class="tbl"><thead><tr><th>Группа</th><th>Институт</th><th>Кафедра</th><th>Уровень</th><th></th></tr></thead><tbody>
          ${rows.map(r => `<tr data-name="${esc(r.name.toLowerCase())}"><td>${esc(r.name)}${r.is_active ? '' : ' · скрыта'}</td><td>${esc(r.institute_code)}</td><td>${esc(r.department)}</td><td>${esc(r.level_code)}</td><td><button class="btn" data-edit="${r.id}">Изменить</button></td></tr>`).join('')}
        </tbody></table>`;
      el.querySelectorAll<HTMLButtonElement>('[data-edit]').forEach(b => b.onclick = () => {editing = rows.find(r => r.id === b.dataset.edit); paint();});
      const cancel = el.querySelector<HTMLButtonElement>('#group-cancel');
      if (cancel) cancel.onclick = () => {editing = undefined; paint();};
      el.querySelector<HTMLInputElement>('#group-search')!.oninput = event => {
        const query = (event.target as HTMLInputElement).value.toLowerCase();
        el.querySelectorAll<HTMLTableRowElement>('[data-name]').forEach(row => row.hidden = !row.dataset.name!.includes(query));
      };
      el.querySelector<HTMLFormElement>('#group-editor')!.onsubmit = async event => {
        event.preventDefault();
        const form = event.currentTarget as HTMLFormElement;
        const button = form.querySelector<HTMLButtonElement>('[type=submit]')!;
        button.disabled = true;
        const data = new FormData(form);
        const body = Object.fromEntries(['name', 'institute_code', 'department', 'level_code'].map(k => [k, String(data.get(k) ?? '').trim()]));
        body.name = body.name.toUpperCase().replace(/[–—−]/g, '-').replace(/\s/g, '');
        try {
          const payload = {...body, is_active: data.has('is_active')};
          if (editing) await pbUpdate('academic_groups', editing.id, payload);
          else await pbCreate('academic_groups', payload);
          await renderAcademicGroups(el);
          toast('Группа сохранена');
        } catch (error) { toast((error as Error).message, 'error'); button.disabled = false; }
      };
    };
    paint();
  } catch (error) {
    el.innerHTML = `<h2>Учебные группы</h2><div class="error">${esc((error as Error).message)}</div><p>Для этого раздела нужна миграция product_v2.</p><a href="#/catalogs">К настройкам приложения</a>`;
  }
}
