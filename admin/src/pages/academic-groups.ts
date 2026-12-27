import { pb, pbList, pbCreate, pbUpdate } from '../pb';
import { esc } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';

interface Group { id: string; name: string; institute_code: string; department: string; direction: string; level_code: string; is_active: boolean }
interface Ref { short?: string; code: string; title: string }

import {header, readGroups} from '../group-import';

export async function renderAcademicGroups(el: HTMLElement, canEdit: boolean) {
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
      `<option value="${esc(r.code)}" ${r.code.toLowerCase() === selected?.toLowerCase() ? 'selected' : ''}>${esc(r.short || r.title)}</option>`).join('');
    const paint = () => {
      el.innerHTML = `<div class="settings-page-head"><a class="settings-back" href="#/catalogs">${icon('left', 15)} Настройки приложения</a><div class="row-between"><div><span class="eyebrow">ДАННЫЕ СТУДЕНТА</span><h1>Учебные группы</h1></div></div></div>
        <p class="muted">Для БИСО-02-23 достаточно кода БИСО. 02 — номер группы, 23 — год набора. Курс меняется 1 сентября, семестр — 1 сентября и 1 января. Код имеет приоритет над прежними записями полных групп.</p>
        <div class="group-actions"><section class="card">
          <h3>Импорт по кодам</h3>
          <p>CSV UTF-8 из Excel или TSV, до 1000 строк. Совпадающие коды обновятся, остальные записи и видимость сохранятся.</p>
          <a download="groups.csv" href="data:text/csv;charset=utf-8,%EF%BB%BF${encodeURIComponent(header+'\r\nБИСО;ИКБ;Пример кафедры;Пример направления;specialist\r\n')}">Скачать шаблон</a>
          <p class="muted">${levels.items.map(l=>esc(l.code+' — '+l.title)).join(' · ')}</p>
          <input type="file" id="import-file" accept=".csv,.tsv" aria-label="Таблица групп">
          <p id="preview" role="status"></p><button class="btn" id="upload" disabled>Применить изменения</button>
        </section><p class="muted">Можно добавить или изменить отдельный код ниже.</p>
        <form id="group-editor" class="card">
          <h3>${editing ? 'Изменить группу' : 'Добавить код'}</h3>
          <label>Код группы<input name="name" required maxlength="30" placeholder="БИСО" value="${esc(editing?.name ?? '')}" /></label>
          <label>Институт<select name="institute_code" required>${options(institutes.items, editing?.institute_code)}</select></label>
          <label>Кафедра<input name="department" required maxlength="160" value="${esc(editing?.department ?? '')}" /></label>
          <label>Направление<input name="direction" maxlength="160" value="${esc(editing?.direction ?? '')}" /></label>
          <label>Уровень<select name="level_code" required>${options(levels.items, editing?.level_code)}</select></label>
          <label><input name="is_active" type="checkbox" ${editing?.is_active !== false ? 'checked' : ''} /> Активна</label>
          <button class="btn btn-primary" type="submit">Сохранить</button>
          ${editing ? '<button class="btn" type="button" id="group-cancel">Отмена</button>' : ''}
        </form></div>
        <label>Найти код, кафедру или направление<input id="group-search" type="search" /></label>
        <table class="tbl"><thead><tr><th>Код</th><th>Институт</th><th>Кафедра</th><th>Направление</th><th>Уровень</th><th></th></tr></thead><tbody>
          ${rows.map(r => `<tr data-name="${esc([r.name,r.department,r.direction,r.institute_code].join(' ').toLowerCase())}"><td>${esc(r.name)}${r.is_active ? '' : ' · скрыта'}</td><td>${esc(institutes.items.find(i=>i.code.toLowerCase()===r.institute_code.toLowerCase())?.short || r.institute_code.toUpperCase())}</td><td>${esc(r.department)}</td><td>${esc(r.direction || '—')}</td><td>${esc(levels.items.find(l=>l.code===r.level_code)?.title || r.level_code)}</td><td><button class="btn" data-edit="${r.id}">Изменить</button></td></tr>`).join('')}
        </tbody></table>`;
      el.querySelector<HTMLInputElement>('#group-search')!.oninput = event => {
        const query = (event.target as HTMLInputElement).value.toLowerCase();
        el.querySelectorAll<HTMLTableRowElement>('[data-name]').forEach(row => row.hidden = !row.dataset.name!.includes(query));
      };
      if (!canEdit) {
        el.querySelectorAll('.group-actions, [data-edit]').forEach(node=>node.remove());
        return;
      }
      el.querySelectorAll<HTMLButtonElement>('[data-edit]').forEach(b => b.onclick = () => {editing = rows.find(r => r.id === b.dataset.edit); paint();});
      const file = el.querySelector<HTMLInputElement>('#import-file')!;
      const preview = el.querySelector<HTMLElement>('#preview')!;
      const upload = el.querySelector<HTMLButtonElement>('#upload')!;
      file.onchange = async () => {
        upload.disabled = true;
        preview.textContent = '';
        const selected = file.files?.[0];
        if (!selected) return;
        file.disabled = true;
        try {
          if (selected.size > 2000000) throw Error('Размер файла превышает 2 МБ');
          const input = new TextDecoder('utf-8',{fatal:true}).decode(await selected.arrayBuffer());
          const changes = readGroups(input,institutes.items,levels.items);
          const updates = changes.filter(c=>rows.some(r=>r.name===c.name)).length;
          preview.textContent = 'Новых кодов — '+(changes.length-updates)+', обновлений — '+updates+'. '+changes.slice(0,5).map(c=>c.name).join(', ');
          upload.onclick = async () => {
            file.disabled = upload.disabled = true;
            try {
              await pb('/api/academic/import',{method:'POST',body:{rows:changes}});
              await renderAcademicGroups(el, canEdit);
              toast('Справочник обновлён');
            } catch(error) {
              preview.textContent = (error as Error).message;
              file.disabled = upload.disabled = false;
            }
          };
          upload.disabled = false;
        } catch(error) { preview.textContent = (error as Error).message; }
        finally { file.disabled = false; }
      };
      const cancel = el.querySelector<HTMLButtonElement>('#group-cancel');
      if (cancel) cancel.onclick = () => {editing = undefined; paint();};
      el.querySelector<HTMLFormElement>('#group-editor')!.onsubmit = async event => {
        event.preventDefault();
        const form = event.currentTarget as HTMLFormElement;
        const button = form.querySelector<HTMLButtonElement>('[type=submit]')!;
        button.disabled = true;
        const data = new FormData(form);
        const body = Object.fromEntries(['name', 'institute_code', 'department', 'direction', 'level_code'].map(k => [k, String(data.get(k) ?? '').trim()]));
        body.name = body.name.toUpperCase().replace(/[–—−]/g, '-').replace(/\s/g, '');
        try {
          const payload = {...body, institute_code:body.institute_code.toLowerCase(), is_active: data.has('is_active')};
          if (editing) await pbUpdate('academic_groups', editing.id, payload);
          else await pbCreate('academic_groups', payload);
          await renderAcademicGroups(el, canEdit);
          toast('Группа сохранена');
        } catch (error) { toast((error as Error).message, 'error'); button.disabled = false; }
      };
    };
    paint();
  } catch (error) {
    el.innerHTML = `<h2>Учебные группы</h2><div class="error">${esc((error as Error).message)}</div><p>Для этого раздела нужна миграция product_v2.</p><a href="#/catalogs">К настройкам приложения</a>`;
  }
}
