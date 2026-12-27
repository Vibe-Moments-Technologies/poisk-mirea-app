import {currentAdmin} from '../auth';
import {domain, domains, entries, states, type Domain} from '../participation';
import { formTemplates, instantiateTemplate } from '../form-templates';
import { profileFields } from '../product-schema';
import { pb, pbList, pbCreate, pbUpdate, pbDelete, fileUrl, pbUid } from '../pb';
import type { Form, FormStep, FormResponse, Post } from '../types';
import { esc, skeletonTable, emptyState, plural, compressImage, fmtDate } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast, openMenu, closeMenu } from '../dialog';
import { generateFormId } from './posts';
import { mountAiButton } from '../ai-global';

// Дата «ГГГГ-ММ-ДД» из ISO-строки PocketBase (для input type=date).
const dayOnly = (d?: string) => (d ? String(d).slice(0, 10) : '');

// Состояние опроса: closed — завершён вручную; expired — дата прошла.
// Приложение по этим же признакам убирает опрос в архив и показывает итог.
export function formState(f: Form, now = Date.now()): 'active' | 'closed' | 'expired' {
  if (f.status === 'closed') return 'closed';
  if (f.end_date && Date.parse(f.end_date) < now) return 'expired';
  return 'active';
}

// Анкеты (survey_kit-подобный JSON): список форм + конструктор шагов
// + страница анкеты (инфо / аналитика / ответы) + ответы.
//
// Типы вопросов (как в Гугл-формах, но только нужное):
//   text_line     — текст (строка)      → answerFormat {type:'text', maxLines:1}
//   text_area     — текст (абзац)       → {type:'text', maxLines:5}
//   single        — один из списка      → {type:'single', textChoices} (плитки)
//   dropdown      — раскрывающийся      → {type:'single', style:'dropdown', textChoices}
//   multiple      — несколько из списка → {type:'multiple', textChoices} (чипы)
//   scale         — шкала 1..N          → {type:'scale', scaleMin, scaleMax}
//   rating        — оценка 1..5 звёзд   → {type:'scale', style:'stars', scaleMin:1, scaleMax:5}
//   date          — дата                → {type:'date'}
//   time          — время               → {type:'time'}
//   pagebreak     — разделитель страниц (не вопрос)
//   note          — заметка: просто текст (не вопрос, в ответах не участвует)
// Легаси-типы старых анкет (bool, integer, instruction) читаются и пишутся как есть.

// ---- Типы анкет ----
// survey       — опрос: есть карточка в приложении, можно спрашивать данные студента
// anon_survey  — анонимный опрос: без вопросов о студенте, метка «анонимный»
// application  — анкета-заявка: кнопка «Заполнить анкету» в карточке мероприятия
const FORM_KINDS: Record<string, { label: string; sub: string }> = {
  registration: {label:'Регистрация',sub:'После отправки участник получит билет с QR-кодом.'},
  application: {label:'Заявка',sub:'Студент отправит заявку на рассмотрение.'},
  survey: { label: 'Опрос', sub: 'Голосование или обратная связь: живёт в разделе опросов без карточки поста. Можно запросить данные из профиля.' },
  anon_survey: { label: 'Анонимный опрос', sub: 'Без данных студента: вопросы о профиле недоступны, в приложении метка «анонимный».' },
};

// ---- Поля профиля студента ----
// «Вопросы о студенте»: приложение подставит значения из профиля,
// пустые — покажет обязательными полями для ввода.
// Список зависит от полей, существующих в системе (профиль приложения).
const STUDENT_FIELDS: { key: string; label: string }[] = [
  { key: 'fio', label: 'ФИО' },
  { key: 'group', label: 'Группа' },
  { key: 'institute', label: 'Институт' },
  { key: 'department', label: 'Кафедра' },
  { key: 'course', label: 'Курс / семестр' },
];

const QTYPES: Record<string, { label: string; isQuestion: boolean; needsChoices: boolean; extra?: 'lines' | 'scale' | 'note' | 'break' | 'student' }> = {
  ...Object.fromEntries(Object.entries(profileFields).map(([key, field]) => ['profile_' + key, {label: field.title + ' · из профиля', isQuestion: true, needsChoices: false}])),
  student: { label: 'Блок студента (старый формат)', isQuestion: true, needsChoices: false, extra: 'student' },
  text_line: { label: 'Текст (строка)', isQuestion: true, needsChoices: false },
  text_area: { label: 'Текст (абзац)', isQuestion: true, needsChoices: false },
  single: { label: 'Один из списка', isQuestion: true, needsChoices: true },
  dropdown: { label: 'Раскрывающийся список', isQuestion: true, needsChoices: true },
  multiple: { label: 'Несколько из списка', isQuestion: true, needsChoices: true },
  scale: { label: 'Шкала', isQuestion: true, needsChoices: false, extra: 'scale' },
  rating: { label: 'Оценка (звёзды 1–5)', isQuestion: true, needsChoices: false, extra: 'scale' },
  date: { label: 'Дата', isQuestion: true, needsChoices: false },
  time: { label: 'Время', isQuestion: true, needsChoices: false },
  pagebreak: { label: 'Разделитель страниц', isQuestion: false, needsChoices: false, extra: 'break' },
  note: { label: 'Заметка (текст без вопроса)', isQuestion: false, needsChoices: false, extra: 'note' },
  // легаси — встречаются в старых анкетах
  bool: { label: 'Да / нет', isQuestion: true, needsChoices: false },
  integer: { label: 'Число', isQuestion: true, needsChoices: false },
};

// ---- Преобразование JSON ↔ плоские шаги ----

interface RawStep {
  id?: string;
  isMandatory?: boolean;
  content?: { text?: string }[];
  description?: string;
  buttonText?: string;
  answerFormat?: { profileField?: string; type?: string; textChoices?: { text?: string; value?: string }[]; style?: string; maxLines?: number; scaleMin?: number; scaleMax?: number; fields?: string[]; maxLength?: number; minValue?: number; maxValue?: number };
}

// JSON → плоский шаг (только для редактирования; тип «одна строка» хранит всё)
function fromDefinition(def: Form['definition']): FormStep[] {
  const raw = (def?.steps ?? []) as RawStep[];
  return raw
    .filter((s) => s.id)
    .map((s) => {
      const af = s.answerFormat;
      const t = af?.type ?? 'note';
      let type: string;
      if (af?.profileField && profileFields[af.profileField]) type = 'profile_' + af.profileField;
      else if (t === 'student') type = 'student';
      else if (t === 'text') type = (af?.maxLines ?? 1) > 1 ? 'text_area' : 'text_line';
      else if (t === 'single' && af?.style === 'dropdown') type = 'dropdown';
      else if (t === 'scale' && af?.style === 'stars') type = 'rating';
      else if (t === 'pagebreak' || t === 'note') type = t;
      else type = t; // single, multiple, scale, bool, integer, date, time
      return {
        id: s.id!,
        text: (s.content ?? []).map((c) => c.text ?? '').join(' ').trim(),
        description: s.description ?? '',
        type,
        mandatory: !!s.isMandatory,
        choices: (af?.textChoices ?? []).map((c) => ({ text: c.text ?? '', value: c.value ?? c.text ?? '' })),
        scaleMin: af?.scaleMin,
        scaleMax: af?.scaleMax,
        maxLength: af?.maxLength,
        minValue: af?.minValue,
        maxValue: af?.maxValue,
        studentFields: af?.fields ?? [],
      };
    });
}

// плоский шаг → JSON survey-формата (контракт приложения)
function stepToRaw(s: FormStep): Record<string, unknown> {
  const base: Record<string, unknown> = {
    id: s.id,
    content: [{ type: 'text', text: s.text || s.id, fontSize: 22 }],
    buttonText: 'Далее',
  };
  if (s.description) base.description = s.description;
  const meta = QTYPES[s.type];
  if (s.type === 'pagebreak') {
    base.answerFormat = { type: 'pagebreak' };
    return base;
  }
  if (s.type === 'note') {
    // заметка: content уже есть, answerFormat нет вообще
    return base;
  }
  if (s.mandatory) base.isMandatory = true;
  if (s.type.startsWith('profile_')) {
    const key = s.type.slice(8);
    const field = profileFields[key];
    if (!field) throw new Error('Неизвестное поле профиля');
    const {title, ...format} = field;
    base.answerFormat = {...format, profileField: key};
    return base;
  }
  switch (s.type) {
    case 'student':
      // Вопросы о студенте: выбранные поля профиля.
      // Приложение подставит значения из профиля, пустые — обязательный ввод.
      base.answerFormat = { type: 'student', fields: s.studentFields ?? [] };
      break;
    case 'text_line':
      base.answerFormat = { type: 'text', maxLines: 1 };
      if (s.maxLength) (base.answerFormat as Record<string, unknown>).maxLength = s.maxLength;
      break;
    case 'text_area':
      base.answerFormat = { type: 'text', maxLines: 5 };
      if (s.maxLength) (base.answerFormat as Record<string, unknown>).maxLength = s.maxLength;
      break;
    case 'integer': {
      const af: Record<string, unknown> = { type: 'integer' };
      if (s.minValue !== undefined && s.minValue !== null) af.minValue = s.minValue;
      if (s.maxValue !== undefined && s.maxValue !== null) af.maxValue = s.maxValue;
      base.answerFormat = af;
      break;
    }
    case 'dropdown':
      base.answerFormat = { type: 'single', style: 'dropdown', textChoices: s.choices ?? [] };
      break;
    case 'scale':
      base.answerFormat = { type: 'scale', scaleMin: s.scaleMin ?? 1, scaleMax: s.scaleMax ?? 5 };
      break;
    case 'rating':
      base.answerFormat = { type: 'scale', style: 'stars', scaleMin: 1, scaleMax: s.scaleMax ?? 5 };
      break;
    case 'single':
    case 'multiple':
      base.answerFormat = { type: s.type, textChoices: s.choices ?? [] };
      break;
    default:
      // date, time, bool, integer — как есть
      base.answerFormat = { type: s.type };
  }
  void meta;
  return base;
}

function toDefinition(formId: string, steps: FormStep[]): Form['definition'] {
  return {
    type: 'ordered',
    id: formId || 'form',
    steps: steps.map(stepToRaw),
  };
}

const slug = (t: string) =>
  t
    .toLowerCase()
    .replace(/[^a-zа-яё0-9]+/gi, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 24) || 'q';

// ---- Список анкет ----

export async function renderForms(el: HTMLElement, key: Domain = 'application') {
  const view=domains[key];
  const surveys=key==='survey';
  const staff=currentAdmin()?.isStaff;
  el.innerHTML=skeletonTable(3);
  try {
    const [list,rows]=await Promise.all([
      pbList<Form>(view.source,{sort:'-is_active,title'}),
      entries(view.table,{fields:'form,state,post'}),
    ]);
    const forms=list.items;
    const metrics=(f:Form)=>{
      const records=rows.filter(r=>r.form===f.id);
      if(surveys) return records.length+' '+plural(records.length,'ответ','ответа','ответов');
      if(key==='application') return records.filter(r=>r.state==='pending').length+' на рассмотрении · '+records.length+' всего';
      return records.filter(r=>r.state!=='cancelled').length+' участников · '+records.filter(r=>r.state==='attended').length+' посетили';
    };
    el.innerHTML=`<div class="row-between"><h2>${view.title}</h2>
      ${staff?`<button class="btn btn-primary auto" id="f-new">${icon('plus',16)} ${view.create}</button>`:''}</div>
      <p class="muted">${view.hint}</p>
      ${!forms.length ? emptyState('Пока пусто',staff?'Создайте первую форму.':'Формы создаёт модератор.') :
      `<div class="form-grid">${forms.map(f=>{
        const url='#/form?id='+f.id+'&section='+key+'s';
        const active=f.is_active&&formState(f)==='active';
        return `<article class="card flow-card">
          <div class="row-between"><span class="badge">${active?'Открыто':!f.is_active?'Черновик':'Завершено'}</span>
          ${staff?`<button class="iconbtn" data-menu="${f.id}" aria-label="Действия с формой">${icon('dots')}</button>`:''}</div>
          <a class="lnk" href="${url}"><b>${esc(f.title)}</b></a>
          <div class="muted">${f.form_id?'#'+esc(f.form_id)+' · ':''}${f.kind==='anon_survey'?'Анонимно · ':''}${fromDefinition(f.definition).length} шагов${key==='registration'?' · '+(f.capacity?f.capacity+' мест на событие':'Без лимита'):''}</div>
          <div>${metrics(f)}</div>
          <a class="btn" href="${url}&sub=${surveys?'analytics':'answers'}">${view.action} →</a>
        </article>`;
      }).join('')}</div>`}`;
    document.getElementById('f-new')?.addEventListener('click',()=>editForm(el,null,()=>renderForms(el,key),false,key));
    el.querySelectorAll<HTMLButtonElement>('[data-menu]').forEach((b) => {
      b.onclick = (e) => {
        e.stopPropagation();
        closeMenu();
        const f = forms.find((x) => x.id === b.dataset.menu)!;
        openMenu(b, [
          { label: 'Редактировать', icon: 'pencil', action: () => editForm(el, f, () => renderForms(el, key)) },
          { label: 'Ответы', icon: 'inbox', action: () => { location.hash = `#/form-responses?id=${f.id}`; } },
          f.status === 'closed'
            ? { label: surveys ? 'Возобновить опрос' : 'Возобновить приём', icon: 'send', action: async () => {
                try {
                  await pbUpdate(view.source, f.id, { status: 'active' });
                  toast('Приём открыт');
                  await renderForms(el, key);
                } catch (er) {
                  toast((er as Error).message, 'error');
                }
              } }
            : { label: surveys ? 'Завершить и подвести итог' : 'Закрыть приём', icon: 'check', action: async () => {
                const ok = await confirmDialog({
                  title: surveys ? 'Завершить опрос?' : 'Закрыть приём?',
                  message: !surveys ? 'Участники больше не смогут отправить форму.' : 'Отвечать на опрос станет нельзя — вместо формы приложение покажет текст итога. Итог можно указать в редакторе, возобновить опрос — из меню.',
                  confirmText: 'Завершить',
                });
                if (!ok) return;
                try {
                  await pbUpdate(view.source, f.id, { status: 'closed' });
                  toast('Приём завершён');
                  await renderForms(el, key);
                } catch (er) {
                  toast((er as Error).message, 'error');
                }
              } },
          { label: 'Удалить', icon: 'trash', danger: true, action: async () => {
            const ok = await confirmDialog({
              title: 'Удалить анкету?',
              message: `«${f.title}» будет удалена. Удаление доступно только для форм без ответов и связанных публикаций.`,
              confirmText: 'Удалить',
              danger: true,
            });
            if (!ok) return;
            try {
              await pbDelete(view.source, f.id);
              toast('Анкета удалена');
              await renderForms(el, key);
            } catch (er) {
              toast((er as Error).message, 'error');
            }
          } },
        ]);
      };
    });
  }
  catch(e){el.innerHTML='<div class="error">'+esc((e as Error).message)+'</div>';}
}

// ---- Этап 2 мастера поста: анкета только что созданного поста ----

// Находит анкету поста (или создаёт пустую) и открывает конструктор шагов.
// «Готово» активирует анкету и возвращает к посту.
export async function renderPostFormQuestions(el: HTMLElement, postId: string) {
  el.innerHTML = `<div class="row-between"><h2>Анкета для поста</h2></div>${skeletonTable(3)}`;
  const post = await pb<Post>(`/api/collections/posts/records/${postId}`);
  let form: Form | null = null;
  if (post.form) {
    try {
      const index = await pb<Form>(`/api/collections/forms/records/${post.form}`);
      form = await pb<Form>(`/api/collections/${domains[domain(index)].source}/records/${post.form}`);
    } catch {
      el.textContent = 'Не удалось загрузить форму. Обновите страницу.';
      return;
    }
  }
  if (!form) {
    const kind = post.type==='survey' ? 'survey' : new URLSearchParams(location.hash.split('?')[1]).get('kind')==='registration' ? 'registration' : 'application';
    form = await pbCreate<Form>(domains[kind].source, {
      kind,form_id:await generateFormId(),
      title: `Анкета: ${post.title}`.slice(0, 100),
      success_text: 'Спасибо! Ваш ответ записан.',
      is_active: false,
      definition: { type: 'ordered', id: 'form', steps: [] },
    });
    await pbUpdate('posts', post.id, { form: form.id });
  }

  const wrap = document.createElement('div');
  el.innerHTML = `<div class="row-between"><h2>Шаг 2 из 2 — анкета поста «${esc(post.title)}»</h2></div>
    <div class="callout">${icon('info', 18)}<span>Соберите вопросы: студент пройдёт их прямо в приложении, ответы будут в соответствующем разделе консоли. Анкета станет активной после кнопки «Готово».</span></div>
    <div id="pfq-host"></div>`;
  const host = document.getElementById('pfq-host')!;
  host.appendChild(wrap);

  await editForm(wrap, form, async () => {
    // Готово: активируем анкету и возвращаемся к посту
    await pbUpdate(domains[domain(form)].source, form.id, { is_active: true });
    toast('Анкета активирована — пост готов');
    location.hash = `#/post?id=${post.id}`;
  }, true);
}

// ---- Редактор анкеты (конструктор шагов) ----
// compact=true: режим «этап 2 мастера поста» — без шапки-заголовка,
// кнопка «Готово» (анкету активирует вызывающий через done()).
async function editForm(el: HTMLElement, form: Form | null, done: () => void, compact = false, initialKind = 'application') {
  const purpose = form?.kind || initialKind;
  const key=domain({kind:purpose});
  const view=domains[key];
  const availableTemplates = {...formTemplates};
  let templatesAvailable = true;
  try {
    const result = await pbList<{id:string;title:string;definition:Form['definition']}>('form_templates');
    for (const row of result.items) availableTemplates['saved_' + row.id] = {title:row.title,steps:fromDefinition(row.definition)};
  } catch (_) { templatesAvailable = false; }
  const steps: FormStep[] = fromDefinition(form?.definition ?? null);
  let dirty = false;

  const paint = () => {
    el.innerHTML = `
    <div class="row-between"><h2>${compact ? 'Вопросы анкеты' : form ? 'Редактировать форму' : view.create}</h2>
      <div class="acts">
        ${compact ? '' : `<a class="btn" href="#/${key}s">${icon('restore', 16)} Назад</a>`}
        <button class="btn" id="f-cancel">${compact ? 'Пропустить' : 'Отмена'}</button>
        <button class="btn btn-primary auto" id="f-save">${icon('check', 16)} ${compact ? 'Готово' : 'Сохранить'}</button>
      </div></div>
    <form id="ff" class="form">
      ${compact ? '' : `<label>Заголовок анкеты*<input id="f-title" value="${esc(form?.title ?? '')}" /></label>
      <label>Тип формы<select id="f-kind">${Object.entries(FORM_KINDS).filter(([k]) => k===purpose||(!form && key==='survey' && domain({kind:k})==='survey')).map(([k, v]) => `<option value="${k}" ${purpose === k ? 'selected' : ''}>${esc(v.label)}</option>`).join('')}</select>
        <span class="hint" id="f-kind-hint">${esc(FORM_KINDS[purpose]?.sub ?? '')}</span></label>
      <label>Текст после отправки<input id="f-success" value="${esc(form?.success_text ?? '')}" placeholder="Мы свяжемся с вами…" /></label>
      <label class="row-inline"><input id="f-active" type="checkbox" ${form ? (form.is_active ? 'checked' : '') : 'checked'} /> Активна (видна в приложении)</label>
      <label class="row-inline"><input id="f-once" type="checkbox" ${key==='registration'?'checked disabled':''} ${form?.one_response_per_device ? 'checked' : ''} /> Один ответ с устройства</label>
      <div id="f-survey-block" style="display:${key==='survey'?'':'none'}">
        <div class="fsec"><div class="fs-title">Карточка опроса</div>
          <label>Автор (кто проводит опрос)<input id="f-author" value="${esc(form?.author_name ?? '')}" placeholder="Например: Карьерный центр РТУ МИРЭА" />
            <span class="hint">Показывается в карточке опроса вместо организации.</span></label>
          <label>Картинка в ленте (jpg/png/webp) — можно перетащить файл сюда<input id="f-image" type="file" accept=".jpg,.jpeg,.jfif,.png,.webp" /></label>
          ${form?.image ? `<img class="cover-prev" src="${esc(fileUrl('surveys', form.id, form.image) ?? '')}" />` : ''}
          <span class="hint">Без картинки приложение покажет свою заглушку для опросов.</span>
        </div>
      </div>
      <div class="fsec"><div class="fs-title">Завершение</div>
        <label>Дата завершения (необязательно)<input id="f-end" type="date" value="${dayOnly(form?.end_date)}" />
          <span class="hint">После этой даты форма перестанет принимать ответы.</span></label>
        <label class="row-inline"><input id="f-closed" type="checkbox" ${form?.status === 'closed' ? 'checked' : ''} /> Закрыть приём</label>
        <div id="f-result-wrap" style="display:${form?.status === 'closed' ? '' : 'none'}">
          <label>Сообщение после закрытия<textarea id="f-result" rows="3" placeholder="Спасибо! Победило название «Полёт». Итоги: 42% голосов…">${esc(form?.result_text ?? '')}</textarea></label>
        </div>
      </div>`}
      ${key==='registration'?`<label>Мест на одно событие<input type="number" step="1" min="0" max="1000000" id="f-capacity" value="${form?.capacity??0}"/><span class="hint">0 — без ограничения. Каждый участник получает один билет.</span></label>`:''}
      <fieldset><legend>Вопросы</legend>
        <label>Добавить готовый набор вопросов<select id="f-template"><option value="">Выберите шаблон</option>${Object.entries(availableTemplates).map(([key,t]) => `<option value="${key}">${esc(t.title)}</option>`).join('')}</select></label>
        <button class="btn" id="f-apply-template" type="button">Добавить вопросы шаблона</button>
        <button class="btn" id="f-save-template" type="button" ${templatesAvailable ? '' : 'disabled'}>Сохранить вопросы как шаблон</button>
        <button class="btn" id="f-delete-template" type="button">Удалить выбранный шаблон</button>
        ${templatesAvailable ? '' : '<p class="hint">Сохранённые шаблоны недоступны: проверьте соединение и миграцию БД.</p>'}
        <div id="f-steps"></div>
        <button class="btn" id="f-add" type="button">${icon('plus', 16)} Добавить вопрос</button>
      </fieldset>
      <div class="note">id вопросов менять нельзя: старые ответы ссылаются на них. Новые анкеты — латиница без пробелов (слаг).</div>
      <div id="f-err" class="error"></div>
    </form>`;

    // Подсказка типа анкеты меняется вместе с выбором; блок «Опрос в ленте»
    // показывается только для самостоятельных опросов (не заявок).
    const kindSel = document.getElementById('f-kind') as HTMLSelectElement | null;
    if (kindSel)
      kindSel.onchange = () => {
        const h = document.getElementById('f-kind-hint');
        if (h) h.textContent = FORM_KINDS[kindSel.value]?.sub ?? '';
        const sb = document.getElementById('f-survey-block');
        if (sb) sb.style.display = key==='survey'?'':'none';
      };
    const closedChk = document.getElementById('f-closed') as HTMLInputElement | null;
    if (closedChk)
      closedChk.onchange = () => {
        const w = document.getElementById('f-result-wrap');
        if (w) w.style.display = closedChk.checked ? '' : 'none';
      };
    // drag&drop картинки опроса
    const fImg = document.getElementById('f-image') as HTMLInputElement | null;
    if (fImg) {
      fImg.addEventListener('dragover', (ev) => {
        ev.preventDefault();
        fImg.classList.add('drop-on');
      });
      fImg.addEventListener('dragleave', () => fImg.classList.remove('drop-on'));
      fImg.addEventListener('drop', (ev) => {
        ev.preventDefault();
        ev.stopPropagation();
        fImg.classList.remove('drop-on');
        const f = [...(ev.dataTransfer?.files ?? [])].find((x) => /\.(jpe?g|jfif|png|webp)$/i.test(x.name));
        if (!f) {
          toast('Это не картинка (нужен jpg, png или webp)', 'error');
          return;
        }
        const dt = new DataTransfer();
        dt.items.add(f);
        fImg.files = dt.files;
        toast('Картинка выбрана');
      });
    }
    // Редактор анкеты открывается поверх страницы — переустанавливаем кнопку ИИ.
    mountAiButton(location.hash);

    const stepsHost = document.getElementById('f-steps')!;

    const paintSteps = () => {
      stepsHost.innerHTML = steps
        .map((s, i) => {
          const meta = QTYPES[s.type] ?? { label: s.type, isQuestion: true, needsChoices: false };
          const head = `
          <div class="step${s.type === 'pagebreak' ? ' step-break' : s.type === 'note' ? ' step-note' : ''}" data-i="${i}" data-step="${i}">
          <div class="step-grip" title="Перетащите, чтобы изменить порядок">${icon('dots', 16)}</div>
          <div class="step-main">
          <div class="step-head">
            <span class="muted">${meta.isQuestion ? i + 1 + '.' : icon(s.type === 'pagebreak' ? 'minus' : 'info', 14)}</span>
            <code class="step-id">${esc(s.id)}</code>
            <span class="badge">${esc(meta.label)}</span>
            ${s.mandatory ? '<span class="badge mand">обязательный</span>' : ''}
            <span class="acts">
              <button class="iconbtn danger" data-del="${i}" title="Удалить">${icon('trash', 16)}</button>
            </span>
          </div>
          <div class="${s.type === 'pagebreak' ? 'step-break-label' : ''}">${esc(s.text) || (s.type === 'pagebreak' ? '— без названия —' : '')}</div>
          ${s.description ? `<div class="hint">${esc(s.description)}</div>` : ''}
          ${s.type === 'student' ? `<div class="chips">${(s.studentFields ?? []).map((f) => `<span class="chip">${esc(STUDENT_FIELDS.find((x) => x.key === f)?.label ?? f)}</span>`).join('') || '<span class="muted">поля не выбраны</span>'}</div>` : ''}
          ${s.choices?.length ? `<div class="chips">${s.choices.map((c) => `<span class="chip">${esc(c.text)}</span>`).join('')}</div>` : ''}
          ${s.type === 'scale' || s.type === 'rating' ? `<div class="hint">шкала ${s.scaleMin ?? 1}–${s.scaleMax ?? 5}</div>` : ''}
          ${s.maxLength ? `<div class="hint">до ${s.maxLength} символов</div>` : ''}
          ${s.minValue !== undefined || s.maxValue !== undefined ? `<div class="hint">диапазон: ${s.minValue ?? '−∞'} … ${s.maxValue ?? '∞'}</div>` : ''}
          <button class="btn" data-edit="${i}" type="button">Изменить</button>
          </div>
        </div>`;
          return head;
        })
        .join('') || '<p class="muted">Вопросов нет — добавьте первый.</p>';

      // ---- Порядок вопросов: перетаскивание за грип ----
      let dragStep: number | null = null;
      stepsHost.querySelectorAll<HTMLElement>('[data-step]').forEach((card) => {
        const idx = +card.dataset.step!;
        card.draggable = true;
        card.addEventListener('dragstart', (e) => {
          dragStep = idx;
          card.classList.add('dragging');
          (e as DragEvent).dataTransfer?.setData('text/plain', String(idx));
          (e as DragEvent).dataTransfer!.effectAllowed = 'move';
        });
        card.addEventListener('dragend', () => {
          card.classList.remove('dragging');
          stepsHost.querySelectorAll('.drop-before').forEach((x) => x.classList.remove('drop-before'));
          dragStep = null;
        });
        card.addEventListener('dragover', (e) => {
          e.preventDefault();
          (e as DragEvent).dataTransfer!.dropEffect = 'move';
          const dstIdx = +(card.dataset.step ?? -1);
          if (dragStep === null || dstIdx === dragStep) return;
          card.classList.add('drop-before');
        });
        card.addEventListener('dragleave', () => card.classList.remove('drop-before'));
        card.addEventListener('drop', (e) => {
          e.preventDefault();
          card.classList.remove('drop-before');
          const raw = (e as DragEvent).dataTransfer?.getData('text/plain');
          const src = dragStep ?? (raw !== undefined && raw !== '' ? +raw : null);
          const dst = +(card.dataset.step ?? -1);
          if (src === null || Number.isNaN(src) || src === dst || dst < 0) return;
          const [moved] = steps.splice(src, 1);
          steps.splice(dst, 0, moved);
          dirty = true;
          paintSteps();
        });
      });

      stepsHost.querySelectorAll<HTMLButtonElement>('[data-del]').forEach((b) => {
        b.onclick = () => {
          steps.splice(+b.dataset.del!, 1);
          dirty = true;
          paintSteps();
        };
      });
      stepsHost.querySelectorAll<HTMLButtonElement>('[data-edit]').forEach((b) => {
        b.onclick = () => editStep(+b.dataset.edit!);
      });
    };

    const editStep = (i: number) => {
      const s = steps[i];
      const isNew = i === -1;
      const dlg = document.createElement('div');
      dlg.className = 'dlg-overlay';

      const typeOpts = Object.entries(QTYPES)
        .filter(([k]) => k !== 'student' || s?.type === 'student')
        .map(([k, v]) => `<option value="${k}">${esc(v.label)}</option>`)
        .join('');

      dlg.innerHTML = `<div class="dlg dlg-wide" role="dialog" aria-modal="true">
        <div class="dlg-title">${isNew ? 'Новый вопрос' : 'Вопрос ' + (i + 1)}</div>
        <div id="s-body"></div>
        <div class="dlg-actions">
          <button class="btn" id="s-cancel">Отмена</button>
          <button class="btn btn-primary" id="s-ok">Готово</button>
        </div></div>`;
      document.body.appendChild(dlg);
      const body = dlg.querySelector('#s-body') as HTMLElement;
      const close = () => dlg.remove();
      (dlg.querySelector('#s-cancel') as HTMLButtonElement).onclick = close;
      dlg.addEventListener('keydown', (ev) => {
        if (ev.key === 'Escape') close();
      });

      // Поля по типу: текст/описание — всегда (кроме pagebreak),
      // варианты — для выбора, границы — для шкалы, обязательность — для вопросов.
      let curType = isNew ? 'text_line' : s.type;
      const curChoices = isNew ? [] : (s.choices ?? []);
      const curStudentFields: string[] = isNew ? [] : [...(s.studentFields ?? [])];
      // Анонимный опрос — вопросы о студенте недоступны
      const kindOf = (document.getElementById('f-kind') as HTMLSelectElement | null)?.value ?? purpose;
      const anon = kindOf === 'anon_survey';

      const paintBody = () => {
        const meta = QTYPES[curType] ?? { label: curType, isQuestion: true, needsChoices: false };
        const isNote = curType === 'note';
        const isBreak = curType === 'pagebreak';
        const needsChoices = meta.needsChoices;
        const needsScale = meta.extra === 'scale';
        const isStudent = curType === 'student';
        body.innerHTML = `
        <label>${isNote ? 'Текст заметки' : isBreak ? 'Название раздела (необязательно)' : isStudent ? 'Заголовок блока (необязательно)' : 'Текст вопроса'}<input id="s-text" value="${esc(isNew ? '' : s.text)}" placeholder="${isStudent ? 'Данные студента' : isNote ? 'Спасибо, что дошли до конца! Если остались вопросы — пишите в карьерный центр.' : isBreak ? 'Например: О вас' : 'Ваша группа?'}" /></label>
        ${isBreak || isStudent ? '' : `<label>Описание (мелким шрифтом под вопросом)<input id="s-desc" value="${esc(isNew ? '' : s.description ?? '')}" placeholder="Необязательно: пояснение, пример…" /></label>`}
        <label>Тип<select id="s-type">${anon ? typeOpts.replace(/<option value="(student|profile_[^"]+)"/g, '<option disabled value="$1"') : typeOpts}</select></label>
        ${
          isStudent
            ? `<div class="fsec">
          <div class="fs-title">Какие данные запросить у студента</div>
          <p class="muted" style="margin:0 0 8px">Если данные уже указаны в профиле — приложение подставит их автоматически, пустые поля будут обязательными.</p>
          <div class="checks">
            ${STUDENT_FIELDS.map((f) => `<label class="row-inline"><input type="checkbox" data-sf="${f.key}" ${curStudentFields.includes(f.key) ? 'checked' : ''} /> ${esc(f.label)}</label>`).join('')}
          </div>
        </div>`
            : ''
        }
        ${
          needsChoices
            ? `<div class="fsec" style="padding:10px">
            <div class="fs-title">Варианты ответа</div>
            <div id="s-choices"></div>
            <button class="btn" id="s-add-choice" type="button">${icon('plus', 14)} Добавить вариант</button>
          </div>`
            : ''
        }
        ${
          needsScale
            ? `<div class="grid2">
          <label>${curType === 'rating' ? 'Максимум звёзд' : 'Шкала от'}<input id="s-smin" type="number" min="1" max="10" value="${(isNew ? 1 : s.scaleMin ?? 1) || 1}" ${curType === 'rating' ? 'disabled' : ''} /></label>
          <label>${curType === 'rating' ? 'Максимум звёзд' : 'до'}<input id="s-smax" type="number" min="2" max="10" value="${(isNew ? 5 : s.scaleMax ?? 5) || 5}" /></label>
        </div>`
            : ''
        }
        ${
          curType === 'text_line' || curType === 'text_area'
            ? `<label>Максимальная длина ответа (символов)<input id="s-maxlen" type="number" min="1" max="2000" value="${(isNew ? (curType === 'text_line' ? 120 : 500) : s.maxLength ?? (curType === 'text_line' ? 120 : 500))}" />
              <span class="hint">Приложение не даст написать длиннее. Типичные значения: группа/ФИО — 60, строка — 120, абзац — 500.</span></label>`
            : ''
        }
        ${
          curType === 'integer'
            ? `<div class="grid2">
              <label>Минимум<input id="s-minv" type="number" value="${isNew ? '' : s.minValue ?? ''}" placeholder="не задан" /></label>
              <label>Максимум<input id="s-maxv" type="number" value="${isNew ? '' : s.maxValue ?? ''}" placeholder="не задан" /></label>
            </div><span class="hint">Приложение проверит диапазон: например 1–6 для курса.</span>`
            : ''
        }
        ${meta.isQuestion && curType !== 'student' ? `<label class="row-inline"><input id="s-mand" type="checkbox" ${!isNew && s.mandatory ? 'checked' : ''} /> Обязательный вопрос</label>` : ''}
        ${isStudent ? '<span class="hint">Поля студента всегда обязательны: пустые придётся заполнить.</span>' : ''}`;

        const typeSel = body.querySelector('#s-type') as HTMLSelectElement;
        typeSel.value = curType; // выбранное значение = текущий тип (иначе всегда «Текст (строка)»)
        typeSel.onchange = () => {
          // сохраняем введённое, чтобы смена типа не стирала текст
          const keepText = (body.querySelector('#s-text') as HTMLInputElement | null)?.value ?? '';
          const keepDesc = (body.querySelector('#s-desc') as HTMLInputElement | null)?.value ?? undefined;
          const keepMand = (body.querySelector('#s-mand') as HTMLInputElement | null)?.checked;
          const keepLen = (body.querySelector('#s-maxlen') as HTMLInputElement | null)?.value ?? undefined;
          curType = typeSel.value;
          paintBody();
          const t2 = body.querySelector('#s-text') as HTMLInputElement | null;
          if (t2) t2.value = keepText || profileFields[curType.slice(8)]?.title || '';
          const d2 = body.querySelector('#s-desc') as HTMLInputElement | null;
          if (d2 && keepDesc !== undefined) d2.value = keepDesc;
          const m2 = body.querySelector('#s-mand') as HTMLInputElement | null;
          if (m2 && keepMand !== undefined && keepMand) m2.checked = true;
          const l2 = body.querySelector('#s-maxlen') as HTMLInputElement | null;
          if (l2 && keepLen) l2.value = keepLen;
          t2?.focus();
        };

        // ---- Поля студента: галочки ----
        body.querySelectorAll<HTMLInputElement>('[data-sf]').forEach((chk) => {
          chk.onchange = () => {
            const key = chk.dataset.sf!;
            if (chk.checked && !curStudentFields.includes(key)) curStudentFields.push(key);
            if (!chk.checked) {
              const idx = curStudentFields.indexOf(key);
              if (idx >= 0) curStudentFields.splice(idx, 1);
            }
          };
        });

        // ---- Варианты: список полей + кнопка «добавить» ----
        const choicesHost = body.querySelector('#s-choices') as HTMLElement | null;
        const paintChoices = () => {
          if (!choicesHost) return;
          choicesHost.innerHTML =
            curChoices
              .map(
                (c, ci) => `
            <div class="choice-row">
              <input class="choice-text" data-ci="${ci}" value="${esc(c.text)}" placeholder="Вариант ${ci + 1}" />
              <button class="iconbtn danger" data-cdel="${ci}" type="button" title="Удалить вариант">${icon('x', 14)}</button>
            </div>`,
              )
              .join('') || '<p class="muted">Вариантов нет — добавьте первый.</p>';
          choicesHost.querySelectorAll<HTMLInputElement>('.choice-text').forEach((inp) => {
            inp.oninput = () => {
              curChoices[+inp.dataset.ci!] = { ...curChoices[+inp.dataset.ci!], text: inp.value };
            };
          });
          choicesHost.querySelectorAll<HTMLButtonElement>('[data-cdel]').forEach((b) => {
            b.onclick = () => {
              curChoices.splice(+b.dataset.cdel!, 1);
              paintChoices();
            };
          });
        };
        paintChoices();
        const addBtn = body.querySelector('#s-add-choice') as HTMLButtonElement | null;
        if (addBtn)
          addBtn.onclick = () => {
            curChoices.push({ text: '', value: '' });
            paintChoices();
            const inputs = choicesHost!.querySelectorAll<HTMLInputElement>('.choice-text');
            inputs[inputs.length - 1]?.focus();
          };
        const txt = body.querySelector('#s-text') as HTMLInputElement;
        txt.focus();
      };
      paintBody();

      (dlg.querySelector('#s-ok') as HTMLButtonElement).onclick = () => {
        const text = (body.querySelector('#s-text') as HTMLInputElement).value.trim();
        const type = curType;
        const meta = QTYPES[type] ?? { label: type, isQuestion: true, needsChoices: false };
        const descEl = body.querySelector('#s-desc') as HTMLInputElement | null;
        const description = descEl ? descEl.value.trim() : '';
        const mandEl = body.querySelector('#s-mand') as HTMLInputElement | null;
        const mandatory = mandEl ? mandEl.checked : false;
        // варианты: пустые тексты выбрасываем, value — слаг текста
        const choices = (curChoices ?? [])
          .map((c) => ({ text: c.text.trim(), value: c.value && c.value !== c.text ? c.value : slug(c.text) }))
          .filter((c) => c.text);
        if (!text && !meta.isQuestion) {
          // pagebreak/note без текста — можно (безымянный раздел)
        } else if (!text) {
          toast('Нужен текст вопроса', 'error');
          return;
        }
        if (meta.needsChoices && choices.length < 2) {
          toast('Добавьте хотя бы два варианта', 'error');
          return;
        }
        if (type === 'student' && curStudentFields.length === 0) {
          toast('Выберите хотя бы одно поле студента', 'error');
          return;
        }
        const sminEl = body.querySelector('#s-smin') as HTMLInputElement | null;
        const smaxEl = body.querySelector('#s-smax') as HTMLInputElement | null;
        const maxlenEl = body.querySelector('#s-maxlen') as HTMLInputElement | null;
        const minvEl = body.querySelector('#s-minv') as HTMLInputElement | null;
        const maxvEl = body.querySelector('#s-maxv') as HTMLInputElement | null;
        // диапазон числа: минимум не больше максимума
        if (type === 'integer' && minvEl && maxvEl && minvEl.value && maxvEl.value && +minvEl.value > +maxvEl.value) {
          toast('Минимум не может быть больше максимума', 'error');
          return;
        }
        const step: FormStep = {
          id: isNew ? 'q_' + crypto.randomUUID().replace(/-/g, '') : s.id,
          text,
          description,
          type,
          mandatory: type === 'student' ? true : mandatory,
          choices: meta.needsChoices ? choices : undefined,
          scaleMin: sminEl ? +sminEl.value : undefined,
          scaleMax: smaxEl ? +smaxEl.value : undefined,
          maxLength: maxlenEl && maxlenEl.value ? Math.max(1, Math.min(2000, +maxlenEl.value)) : undefined,
          minValue: minvEl && minvEl.value ? +minvEl.value : undefined,
          maxValue: maxvEl && maxvEl.value ? +maxvEl.value : undefined,
          studentFields: type === 'student' ? [...curStudentFields] : undefined,
        };
        if (isNew) steps.push(step);
        else steps[i] = step;
        dirty = true;
        close();
        paintSteps();
      };
    };

    paintSteps();
    document.getElementById('f-delete-template')!.onclick = async () => {
      const select = document.getElementById('f-template') as HTMLSelectElement;
      const key = select.value;
      if (!key.startsWith('saved_')) { toast('Выберите сохранённый шаблон', 'error'); return; }
      if (!(await confirmDialog({title:'Удалить шаблон?', message:'Уже созданные анкеты сохранят свои вопросы.', confirmText:'Удалить', danger:true}))) return;
      try {
        await pbDelete('form_templates', key.slice(6));
        delete availableTemplates[key];
        select.selectedOptions[0].remove();
        toast('Шаблон удалён');
      } catch (error) { toast((error as Error).message, 'error'); }
    };
    document.getElementById('f-save-template')!.onclick = async () => {
      if (!steps.length) { toast('Сначала добавьте вопросы', 'error'); return; }
      const title = window.prompt('Название шаблона')?.trim();
      if (!title) return;
      try {
        const saved = await pbCreate<{id:string}>('form_templates', {title,owner:pbUid(),definition:toDefinition('template',steps)});
        availableTemplates['saved_' + saved.id] = {title,steps:steps.map(s => ({...s}))};
        const select = document.getElementById('f-template') as HTMLSelectElement;
        select.add(new Option(title,'saved_' + saved.id));
        toast('Шаблон сохранён');
      } catch(error) { toast((error as Error).message,'error'); }
    };
    document.getElementById('f-apply-template')!.onclick = () => {
      const key = (document.getElementById('f-template') as HTMLSelectElement).value;
      if (!key) return;
      const additions = key.startsWith('saved_') ? availableTemplates[key].steps.map(step => ({...step,id:'q_' + crypto.randomUUID().replace(/-/g,'')} as FormStep)) : instantiateTemplate(key);
      const kind = (document.getElementById('f-kind') as HTMLSelectElement | null)?.value ?? form?.kind;
      if (kind === 'anon_survey' && additions.some(s => s.type === 'student' || s.type.startsWith('profile_'))) {
        toast('Для анонимного опроса выберите шаблон без персональных данных', 'error'); return;
      }
      steps.push(...additions); dirty = true; paintSteps();
    };

    (document.getElementById('f-add') as HTMLButtonElement).onclick = () => editStep(-1);
    (document.getElementById('f-cancel') as HTMLButtonElement).onclick = done;
    (document.getElementById('f-save') as HTMLButtonElement).onclick = async () => {
      const err = document.getElementById('f-err')!;
      err.textContent = '';
      if (steps.length === 0) {
        err.textContent = 'Добавьте хотя бы один вопрос.';
        return;
      }
      const kind = (document.getElementById('f-kind') as HTMLSelectElement | null)?.value ?? purpose;
      if (kind === 'anon_survey' && steps.some((x) => x.type === 'student' || x.type.startsWith('profile_'))) {
        err.textContent = 'Анонимный опрос не может содержать вопросы о студенте — удалите этот блок или смените тип анкеты.';
        return;
      }
      // Дубли id шагов: ответы пишутся по id, дубли «зеркалят» поля
      // и портят аналитику. Предупреждаем до сохранения.
      const dups = steps
        .map((s) => s.id.trim())
        .filter((id, i, arr) => arr.indexOf(id) !== i && id !== '');
      if (dups.length) {
        const uniq = [...new Set(dups)].join('», «');
        err.textContent = `У шагов одинаковые id: «${uniq}». Ответы будут затирать друг друга — переименуйте id (кнопка «Изменить» у вопроса).`;
        return;
      }
      try {
        // Общие поля опроса (автор, картинка, завершение) — читаем из DOM один раз.
        const surveyFields = (): Record<string, unknown> => {
          const endEl = document.getElementById('f-end') as HTMLInputElement | null;
          const closedEl = document.getElementById('f-closed') as HTMLInputElement | null;
          const resEl = document.getElementById('f-result') as HTMLTextAreaElement | null;
          const authEl = document.getElementById('f-author') as HTMLInputElement | null;
          return {
            author_name: authEl ? authEl.value.trim() : '',
            end_date: endEl && endEl.value ? new Date(endEl.value + 'T23:59:59.000Z').toISOString() : '',
            status: closedEl && closedEl.checked ? 'closed' : 'active',
            result_text: resEl ? resEl.value.trim() : '',
          };
        };
        const capacity = document.getElementById('f-capacity') as HTMLInputElement | null;
        if(capacity && (!capacity.reportValidity() || capacity.value==='')){
          err.textContent='Укажите количество мест или 0 для регистрации без ограничений.';
          return;
        }
        const seats = capacity?{capacity:Number(capacity.value)}:{};
        if (form) {
          const payload: Record<string, unknown> = { definition: toDefinition(form.id, steps),...seats };
          if (!compact) {
            const title = (document.getElementById('f-title') as HTMLInputElement).value.trim();
            if (!title) {
              err.textContent = 'Укажите заголовок.';
              return;
            }
            payload.title = title;
            payload.kind = kind;
            payload.success_text = (document.getElementById('f-success') as HTMLInputElement).value.trim();
            payload.is_active = (document.getElementById('f-active') as HTMLInputElement).checked;
            payload.one_response_per_device = (document.getElementById('f-once') as HTMLInputElement).checked;
            Object.assign(payload, surveyFields());
          }
          await pbUpdate(view.source, form.id, payload);
          await uploadFormImage(form.id);
        } else if (!compact) {
          const title = (document.getElementById('f-title') as HTMLInputElement).value.trim();
          if (!title) {
            err.textContent = 'Укажите заголовок.';
            return;
          }
          const created = await pbCreate<Form>(view.source, {
            title,
            kind,
            form_id: await generateFormId(),
            success_text: (document.getElementById('f-success') as HTMLInputElement).value.trim(),
            is_active: (document.getElementById('f-active') as HTMLInputElement).checked,
            one_response_per_device: (document.getElementById('f-once') as HTMLInputElement).checked,
            definition: toDefinition('', steps),
            ...surveyFields(),...seats,
          });
          await uploadFormImage(created.id);
        } else {
          throw new Error('Нет анкеты для сохранения');
        }
        toast('Изменения сохранены');
        done();
      } catch (e) {
        err.textContent = (e as Error).message;
      }
    };
  };

  // Картинка опроса: отдельный multipart-запрос со сжатием до 2 МБ.
  const uploadFormImage = async (formId: string) => {
    const inp = document.getElementById('f-image') as HTMLInputElement | null;
    const file = inp?.files?.[0];
    if (!file || file.size === 0) return;
    const mf = new FormData();
    mf.append('image', await compressImage(file));
    await pbUpdate('surveys', formId, mf);
  };

  // ИИ-помощник анкеты: JSON приходит из глобальной панели (кнопка в шапке).
  (window as unknown as { onaiapply?: (e: CustomEvent) => void }).onaiapply = (e) => {
    if (e.detail?.kind !== 'form') return;
    const d = e.detail.data as { title?: string; kind?: string; success_text?: string; definition?: { steps?: unknown[] }; one_response_per_device?: boolean };
    if (d.title) {
      const t = document.getElementById('f-title') as HTMLInputElement | null;
      if (t) t.value = String(d.title);
    }
    if (d.kind) {
      const k = document.getElementById('f-kind') as HTMLSelectElement | null;
      if (k && Array.from(k.options).some(option => option.value === d.kind)) {
        k.value = String(d.kind);
        k.onchange?.(new Event('change'));
      }
    }
    if (d.success_text) {
      const s = document.getElementById('f-success') as HTMLInputElement | null;
      if (s) s.value = String(d.success_text);
    }
    if (typeof d.one_response_per_device === 'boolean') {
      const o = document.getElementById('f-once') as HTMLInputElement | null;
      if (o) o.checked = d.one_response_per_device;
    }
    if (d.definition?.steps?.length) {
      const generated = fromDefinition({ type: 'ordered', id: 'form', steps: d.definition.steps as never[] });
      steps.splice(0, steps.length, ...generated);
      dirty = true;
      paint();
    }
    el.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  paint();
  void dirty;
}

// ---- Страница анкеты: инфо и статистика / аналитика / все ответы ----

const FORM_TOUR_KEY = 'tour_form_v1';

export async function renderFormPage(el: HTMLElement, formId: string, sub = 'info') {
  el.innerHTML = `<div class="row-between"><h2>Анкета</h2></div>${skeletonTable(3)}`;

  let form: Form;
  let responses: FormResponse[];
  let postTitles: Map<string, string> = new Map();
  let linkedPosts: Post[] = [];
  try {
    const index=await pb<Form>('/api/collections/forms/records/'+formId);
    const view=domains[domain(index)];
    const [f, r, p] = await Promise.all([
      pb<Form>('/api/collections/'+view.source+'/records/'+formId),
      entries(view.table, { filter: `form="${formId}"` }),
      pbList<Post>('posts', { fields: 'id,title,form,status' }),
    ]);
    form = f;
    responses = r;
    postTitles = new Map(p.items.map((x) => [x.id, x.title]));
    linkedPosts = p.items.filter((x) => x.form === formId);
  } catch (e) {
    el.innerHTML = `<div class="row-between"><h2>Анкета</h2></div><div class="error">${esc((e as Error).message)}</div>`;
    return;
  }

  const key=domain(form);
  const view=domains[key];
  const allSteps = fromDefinition(form.definition ?? null);
  const steps = allSteps.filter((s) => s.type !== 'instruction' && s.type !== 'note' && s.type !== 'pagebreak');
  const postTitle = (id: string) => postTitles.get(id) ?? id;

  const questionAnalytics = (s: FormStep): string => {
    const vals = responses.map((r) => (r.answers ?? {})[s.id]).filter((v) => v !== undefined && v !== '');
    const n = vals.length;
    if (n === 0) {
      return `<div class="qa"><div class="qa-q">${esc(s.text)}<span class="qa-n">${n} ${plural(n, 'ответ', 'ответа', 'ответов')}</span></div><p class="muted">Пока нет данных.</p></div>`;
    }
    // выбор: распределение по вариантам
    if (s.type === 'single' || s.type === 'multiple' || s.type === 'dropdown' || s.type === 'bool' || s.type === 'scale' || s.type === 'rating') {
      const counts = new Map<string, number>();
      for (const v of vals) {
        const items = Array.isArray(v) ? v : [v];
        for (const it of items) counts.set(String(it), (counts.get(String(it)) ?? 0) + 1);
      }
      const label = (key: string) => {
        const found = s.choices?.find((c) => c.value === key)?.text;
        if (found) return found;
        if (s.type === 'scale' || s.type === 'rating') return key + ' из ' + String(s.scaleMax ?? 5) + (s.type === 'rating' ? ' звёзд' : '');
        return key;
      };
      const rows = [...counts.entries()].sort((a, b) => {
        // шкалы сортируем по значению, остальное — по частоте
        if (s.type === 'scale' || s.type === 'rating') return +a[0] - +b[0];
        return b[1] - a[1];
      });
      const total = [...counts.values()].reduce((a, b) => a + b, 0);
      return `<div class="qa"><div class="qa-q">${esc(s.text)}<span class="qa-n">${n} ${plural(n, 'ответ', 'ответа', 'ответов')}</span></div>
        ${rows.map(([k, c]) => `<div class="qbar-row"><span class="qbar-label">${esc(label(k))}</span><div class="qbar"><div class="qbar-fill${c === Math.max(...counts.values()) ? ' top' : ''}" style="width:${Math.round((c / total) * 100)}%"></div></div><span class="qbar-n">${c}</span></div>`).join('')}
      </div>`;
    }
    // «Вопросы о студенте»: график по каждому полю, кроме ФИО
    if (s.type === 'student') {
      const fields = (s as FormStep).studentFields ?? ['fio', 'group', 'institute', 'department', 'course'];
      const FIELD_LABELS: Record<string, string> = {
        fio: 'ФИО',
        group: 'Группа',
        institute: 'Институт',
        department: 'Кафедра',
        course: 'Курс/семестр',
      };
      const blocks = fields
        .filter((f) => f !== 'fio') // ФИО — уникальный текст, графика не выйдет
        .map((f) => {
          const fv = vals
            .map((v) => (v && typeof v === 'object' && !Array.isArray(v) ? String((v as Record<string, unknown>)[f] ?? '') : ''))
            .filter((x) => x !== '');
          if (!fv.length) return '';
          const counts = new Map<string, number>();
          for (const x of fv) counts.set(x, (counts.get(x) ?? 0) + 1);
          const rows = [...counts.entries()].sort((a, b) => b[1] - a[1]);
          const total = fv.length;
          const max = Math.max(...counts.values());
          return `<div class="qa">
            <div class="qa-q">${esc(FIELD_LABELS[f] ?? f)}<span class="qa-n">${total} ${plural(total, 'значение', 'значения', 'значений')}</span></div>
            ${rows.map(([k, c]) => `<div class="qbar-row"><span class="qbar-label">${esc(k)}</span><div class="qbar"><div class="qbar-fill${c === max ? ' top' : ''}" style="width:${Math.round((c / total) * 100)}%"></div></div><span class="qbar-n">${c}</span></div>`).join('')}
          </div>`;
        })
        .join('');
      return blocks || `<div class="qa"><div class="qa-q">${esc(s.text)}<span class="qa-n">${n} ${plural(n, 'ответ', 'ответа', 'ответов')}</span></div><p class="muted">Пока нет данных по полям студента.</p></div>`;
    }
    // текст (и student-объекты): топ-5 значений
    const texts = vals.map((v) => fmtAnswer(v)).filter((t) => t !== '—');
    const freq = new Map<string, number>();
    for (const t of texts) freq.set(t, (freq.get(t) ?? 0) + 1);
    const top = [...freq.entries()].sort((a, b) => b[1] - a[1]).slice(0, 5);
    return `<div class="qa"><div class="qa-q">${esc(s.text)}<span class="qa-n">${n} ${plural(n, 'ответ', 'ответа', 'ответов')}</span></div>
      ${top.map(([t, c]) => `<div class="qtop"><span class="qtop-t">${esc(t.length > 60 ? t.slice(0, 60) + '…' : t)}</span><span class="muted">×${c}</span></div>`).join('')}
      ${texts.length > 5 ? `<p class="muted" style="margin-top:6px">Показаны ${Math.min(5, top.length)} из ${freq.size} уникальных — все в таблице «Все ответы» и в CSV.</p>` : ''}
    </div>`;
  };

  const csv = async () => {
    const poll = form.kind==='anon_survey' || form.kind==='survey';
    const cols = ['Дата',...(poll?[]:['Публикация','Статус','Комментарий']), ...steps.map(s=>s.text)];
    const escCsv = (v:string) => '"' + (/^\s*[=+@-]/.test(v)?"'":"") + v.replace(/"/g,'""') + '"';
    const lines = [cols.map(escCsv).join(';')];
    for (const r of responses) {
      const a = r.answers ?? {};
      lines.push([r.created,...(poll?[]:[r.post?postTitle(r.post):'',states[r.state??'']??'',r.comment??'']), ...steps.map((s) => fmtAnswer(a[s.id]))].map(escCsv).join(';'));
    }
    const blob = new Blob(['\ufeff' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8' });
    // Показываем нативный диалог «Сохранить как» — файл точно попадёт в
    // выбранное место с нормальным именем (программное скачивание в
    // некоторых браузерах терялось во временных папках с uuid-именами).
    // File System Access API есть во всех свежих Chrome/Edge; для остальных — откат.
    const suggested = `answers-${(form.title || form.id).replace(/[^\wа-яА-ЯёЁ-]+/g, '_').slice(0, 40)}.csv`;
    const savePicker = (window as unknown as { showSaveFilePicker?: (o: unknown) => Promise<FileSystemWritableFileStream> }).showSaveFilePicker;
    if (typeof savePicker === 'function') {
      try {
        const handle = await savePicker.call(window, {
          suggestedName: suggested,
          types: [{ description: 'CSV для Excel', accept: { 'text/csv': ['.csv'] } }],
        });
        const w = await (handle as unknown as { createWritable: () => Promise<WritableStream> }).createWritable();
        await (w as unknown as { write: (b: Blob) => Promise<void> }).write(blob);
        await (w as unknown as { close: () => Promise<void> }).close();
        toast(`Файл сохранён: ${suggested}`);
        return;
      } catch (e) {
        const msg = (e as Error)?.name ?? '';
        if (msg === 'AbortError') return; // пользователь передумал — это не ошибка
        // другое (нет прав и т.п.) — катимся к откату ниже
      }
    }
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = suggested;
    a.rel = 'noopener';
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 30_000);
  };

  // ---- Шапка: назад (слева), редактировать, экспорт ----
  el.innerHTML = `
    <div class="row-between">
      <button class="btn" id="back">${icon('restore', 16)} ${view.title}</button>
      <div class="acts">
        <button class="btn" id="f-edit" ${currentAdmin()?.isStaff?'':'hidden'}>${icon('pencil', 16)} Редактировать</button>
        ${responses.length ? `<button class="btn" id="csv">${icon('download', 16)} CSV (Excel)</button>` : ''}
      </div>
    </div>
    <div class="tabs">
      <button class="tab${sub === 'info' ? ' on' : ''}" data-sub="info">Инфо и статистика</button>
      <button class="tab${sub === 'analytics' ? ' on' : ''}" data-sub="analytics">Аналитика</button>
      <button class="tab${sub === 'answers' ? ' on' : ''}" data-sub="answers">${view.action}</button>
    </div>
    <div id="form-sub"></div>`;

  document.getElementById('back')!.onclick = () => (location.hash = '#/'+key+'s');
  document.getElementById('csv')?.addEventListener('click', csv);
  if(!currentAdmin()?.isStaff) document.getElementById('f-edit')!.remove();
  else document.getElementById('f-edit')!.onclick = () => editForm(el, form, () => void renderFormPage(el, formId, 'info'));
  el.querySelectorAll<HTMLButtonElement>('[data-sub]').forEach((b) => {
    b.onclick = () => void renderFormPage(el, formId, b.dataset.sub);
  });

  const host = document.getElementById('form-sub')!;
  if (sub === 'info') {
    host.innerHTML = `
      <h2>${esc(form.title)}</h2>
      <div class="kpis">
        <div class="kpi"><div class="kpi-n">${responses.length}</div><div class="kpi-l">${plural(responses.length, 'ответ', 'ответа', 'ответов')}</div></div>
        <div class="kpi"><div class="kpi-n">${steps.length}</div><div class="kpi-l">${plural(steps.length, 'вопрос', 'вопроса', 'вопросов')}</div></div>
        ${key==='registration'?`<div class="kpi"><div class="kpi-n">${responses.filter(r=>r.state==='attended').length}</div><div class="kpi-l">посетили</div></div>`:''}
        <div class="kpi"><div class="kpi-n">${linkedPosts.length}</div><div class="kpi-l">привязанных ${plural(linkedPosts.length, 'поста', 'постов', 'постов')}</div></div>
      </div>
      <dl class="pv-dl">
        <dt>Тип</dt><dd>${esc(FORM_KINDS[form.kind ?? 'application']?.label ?? 'Анкета-заявка')}</dd>
        ${form.form_id ? `<dt>Публичный ID</dt><dd><span class="pid">#${esc(form.form_id)}</span></dd>` : ''}
        <dt>Статус</dt><dd>${formState(form) === 'closed' ? 'приём закрыт' : formState(form) === 'expired' ? `срок прошёл ${fmtDate(form.end_date)}` : form.is_active ? 'идёт — виден в приложении' : 'не активна — скрыта из приложения'}</dd>
        ${form.author_name ? `<dt>Автор</dt><dd>${esc(form.author_name)}</dd>` : ''}
        ${form.end_date ? `<dt>Завершение</dt><dd>${fmtDate(form.end_date)}${formState(form) === 'expired' ? ' (прошла)' : ''}</dd>` : ''}
        ${formState(form) === 'closed' ? `<dt>Итог</dt><dd>${esc(form.result_text || '—')}</dd>` : ''}
        <dt>Один ответ с устройства</dt><dd>${form.one_response_per_device ? 'да' : 'нет'}</dd>
        <dt>Текст после отправки</dt><dd>${esc(form.success_text || '—')}</dd>
        ${form.image ? `<dt>Картинка</dt><dd><img class="cover-prev" style="max-width:160px" src="${esc(fileUrl('surveys', form.id, form.image) ?? '')}" alt="" /></dd>` : ''}
        ${linkedPosts.length ? `<dt>Посты</dt><dd>${linkedPosts.map((p) => `<a class="lnk" href="#/post?id=${p.id}">${esc(p.title)}</a>`).join('<br>')}</dd>` : ''}
      </dl>
      <h3 class="sec">Вопросы анкеты</h3>
      ${allSteps.map((s, i) => `<div class="qa"><div class="qa-q"><span>${s.type === 'pagebreak' ? '— раздел —' : s.type === 'note' ? 'заметка' : i + 1 + '.'} ${esc(s.text) || '—'}</span><span class="qa-n">${esc(QTYPES[s.type]?.label ?? s.type)}${s.mandatory ? ' · обязательный' : ''}</span></div>${s.choices?.length ? `<div class="chips">${s.choices.map((c) => `<span class="chip">${esc(c.text)}</span>`).join('')}</div>` : ''}</div>`).join('') || emptyState('Вопросов нет', 'Откройте редактор и добавьте вопросы.')}`;
  } else if (sub === 'analytics') {
    host.innerHTML = responses.length
      ? `<div class="qalist">${steps.map(questionAnalytics).join('')}</div>`
      : emptyState('Ответов пока нет', 'Как только студенты заполнят анкету в приложении, здесь появятся графики.');
  } else {
    const qr=new URLSearchParams(location.hash.split('?')[1]).get('ticket');
    const actions = (r:FormResponse) => {
      if(key==='survey') return '';
      const state=esc(states[r.state??'']??'');
      if(key==='registration') return `<td><span class="badge">${state}</span>
        ${r.state==='confirmed'?`<button class="btn auto" data-scan="${r.id}">Отметить вход</button>`:''}
        </td>`;
      return `<td><div class="flow-review">
        <select aria-label="Решение">${['pending','approved','rejected'].map(s=>`<option value="${s}" ${r.state===s?'selected':''}>${states[s]}</option>`).join('')}</select>
        <textarea rows="2" placeholder="Комментарий студенту" maxlength="1000">${esc(r.comment||'')}</textarea>
        <button class="btn auto" data-review="${r.id}">Сохранить</button>
      </div></td>`;
    };
    host.innerHTML=responses.length?`<div class="row-between">
      <input type="search" id="entry-search" placeholder="Найти по ответу или публикации" aria-label="Найти ответ"/>
      ${key!=='survey'?`<select id="entry-state" aria-label="Статус"><option value="">Все статусы</option>${(key==='registration'?['confirmed','attended','cancelled']:['pending','approved','rejected']).map(s=>`<option value="${s}">${states[s]}</option>`).join('')}</select>`:''}
    </div><div class="tbl-wrap"><table class="tbl"><thead><tr>
      <th>Дата</th>${key==='survey'?'':'<th>Публикация</th><th>Статус</th>'}
      ${steps.map(s=>`<th>${esc(s.text)}</th>`).join('')}
    </tr></thead><tbody>${responses.map(r=>`<tr data-entry="${r.id}" data-state="${r.state??''}">
      <td>${esc(fmtDate(r.created))}</td>
      ${key==='survey'?'':`<td>${esc(postTitle(r.post))}</td>`}${actions(r)}
      ${steps.map(s=>`<td>${esc(fmtAnswer(r.answers?.[s.id]))}</td>`).join('')}
    </tr>`).join('')}</tbody></table></div>`:emptyState('Записей пока нет','Здесь появятся данные после первой отправки.');
    if(key==='registration' && qr){
      const match=responses.find(r=>r.ticket===qr);
      const note=document.createElement('p');
      note.className='callout';
      note.textContent=!match?'Билет не найден или недоступен.': match.state!=='confirmed'?states[match.state!]:'Билет найден. Проверьте участника и подтвердите вход.';
      host.prepend(note);
    }
    const search=host.querySelector<HTMLInputElement>('#entry-search');
    const state=host.querySelector<HTMLSelectElement>('#entry-state');
    const filter=()=>host.querySelectorAll<HTMLTableRowElement>('[data-entry]').forEach(row=>{
      row.hidden=!!(state?.value&&state.value!==row.dataset.state)||!(row.textContent||'').toLowerCase().includes(search?.value.trim().toLowerCase()||'');
    });
    search?.addEventListener('input',filter);
    state?.addEventListener('change',filter);
    for(const button of host.querySelectorAll<HTMLButtonElement>('[data-review],[data-scan]')){
      const row=button.closest('tr')!;
      const item=responses.find(r=>r.id===row.dataset.entry)!;
      if(qr && qr===item.ticket){row.classList.add('scanned');row.scrollIntoView({block:'center'});}
      button.onclick=async()=>{
        const review=!!button.dataset.review;
        const ticket=review?'':qr===item.ticket?qr:window.prompt('Введите код с билета участника')?.trim();
        if(!review && !ticket)return;
        if(!review && !(await confirmDialog({title:'Отметить вход?',message:postTitle(item.post),confirmText:'Подтвердить'})))return;
        const body=review?{id:item.id,state:row.querySelector('select')!.value,comment:row.querySelector('textarea')!.value}:{id:item.id,ticket};
        button.disabled=true;
        try{
          const result=await pb<{state:string}>('/api/participation/'+view.table+(review?'/review':'/check-in'),{method:'POST',body});
          toast(review?'Решение сохранено':'Вход отмечен');
          item.state=result.state;
          if(review) item.comment=row.querySelector('textarea')!.value;
          row.dataset.state=result.state;
          if(!review){
            button.parentElement!.textContent=states[result.state];
            if(qr===item.ticket)host.querySelector('.callout')!.textContent='Вход отмечен';
          }
          filter();
        }catch(e){toast((e as Error).message,'error');}
        finally{button.disabled=false;}
      };
    }
  }

  // Онбординг-попап (один раз): что за страница и к чему относится в приложении.
  if (!localStorage.getItem(FORM_TOUR_KEY)) {
    localStorage.setItem(FORM_TOUR_KEY, '1');
    const d = document.createElement('div');
    d.className = 'dlg-overlay';
    d.innerHTML = `<div class="dlg" role="dialog" aria-modal="true">
      <div class="dlg-title">Страница анкеты</div>
      <div class="tour-body">
        <p>Это карточка одной анкеты — как студенты видят её в приложении.</p>
        <p><b>Инфо и статистика</b> — сводка: сколько ответов, вопросов, уникальных устройств, какие посты используют анкету.</p>
        <p><b>Аналитика</b> — графики по каждому вопросу: как голосуют и что пишут студенты.</p>
        <p><b>Все ответы</b> — таблица построчно и выгрузка CSV для Excel.</p>
        <p class="muted">Редактирование вопросов — кнопка «Редактировать» или в списке анкет.</p>
      </div>
      <div class="dlg-actions"><button class="btn btn-primary" id="tour-ok">Понятно</button></div>
    </div>`;
    document.body.appendChild(d);
    (d.querySelector('#tour-ok') as HTMLButtonElement).onclick = () => d.remove();
  }
}

const fmtAnswer = (v: unknown): string => {
  if (v == null) return '—';
  if (Array.isArray(v)) return v.map((x) => fmtAnswer(x)).join(', ');
  if (typeof v === 'object') {
    // student-ответ: {fio: '…', group: '…', …} → «ФИО: …, Группа: …»
    const LABELS: Record<string, string> = { fio: 'ФИО', group: 'группа', institute: 'институт', department: 'кафедра', course: 'курс' };
    return Object.entries(v as Record<string, unknown>)
      .filter(([, val]) => val != null && val !== '')
      .map(([k, val]) => `${LABELS[k] ?? k}: ${String(val)}`)
      .join('; ');
  }
  return String(v);
};
