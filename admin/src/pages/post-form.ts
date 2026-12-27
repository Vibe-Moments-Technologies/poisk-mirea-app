import { loadContentTypes, sectionTitles } from '../content-types';
import { pb, pbList, pbCreate, pbUpdate, fileUrl, fromDay, dayValue, fromDatetime, datetimeValue } from '../pb';
import type { Post, Org, Form } from '../types';
import { CAMPUSES, educationOptions, FORMATS } from '../catalogs';
import { esc, skeletonTable, mdToHtml, plural, compressImage } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';
import { currentAdmin } from '../auth';
import { generatePostId } from './posts';

function checks(name: string, items: { id: string; title?: string; short?: string }[], selected: string[] | null | undefined): string {
  return `<div class="checks">${items
    .map((i) => `<label><input type="checkbox" name="${name}" value="${esc(i.id)}" ${(selected ?? []).includes(i.id) ? 'checked' : ''}/> ${esc(i.title ?? i.short ?? i.id)}</label>`)
    .join('')}</div>`;
}

// Сценарная форма поста. Поля появляются по контексту:
// - отклик: сегмент «Анкета | Внешняя ссылка» (по умолчанию анкета);
// - тип «Опрос» → анкета обязательна, внешняя ссылка недоступна;
// - статус выбирается кнопками («Опубликовать» / «В черновики»), а не select'ом;
// - вес приоритета — ползунок 0–10 (в БД ×100, совместимо со старым масштабом);
// - автор: организация ИЛИ ФИО публикующего (author_name, без организации).
// После создания поста с анкетой — переход к конструктору анкеты (этап 2).
export async function renderPostForm(el: HTMLElement, id: string | null) {
  const admin = currentAdmin();
  const isOrgMember = !!admin?.isOrg;
  const myOrg = (await import('../pb')).pbOrg();
  el.innerHTML = `<div class="row-between"><h2>${id ? 'Редактировать пост' : 'Новый пост'}</h2>
    <a class="btn" href="#/posts">${icon('restore', 16)} Назад к постам</a></div>${skeletonTable(3)}`;

  let post: Post | null = null;
  let orgs: Org[] = [];
  let institutes, levels;
  let forms: Form[] = [];
  try {
    const o = await pbList<Org>('organizations', { sort: 'name' });
    orgs = o.items.filter((x) => x.type !== 'hidden' && x.type !== 'system');
    if (id) post = await pb<Post>(`/api/collections/posts/records/${id}`);
    [institutes, levels] = await Promise.all([
      educationOptions('institutes', post?.institutes ?? []),
      educationOptions('levels', post?.directions ?? []),
    ]);
    forms = (await pbList<Form>('forms', {})).items;
  } catch (e) {
    el.innerHTML = `<h2>Пост</h2><div class="error">${esc((e as Error).message)}</div>`;
    return;
  }
  // Сотрудник видит только свою организацию и не выбирает её.
  if (isOrgMember && myOrg) orgs = orgs.filter((x) => x.id === myOrg);

  const v = (k: keyof Post, d = '') => (post ? String(post[k] ?? d) : d);
  const orgOpts = orgs
    .map((o) => `<option value="${o.id}" ${post?.organization === o.id ? 'selected' : ''}>${esc(o.name)}</option>`)
    .join('');
  const contentTypes = await loadContentTypes();
  const typeOpts = (['events', 'career', 'surveys'] as const).map(section =>
    `<optgroup label="${sectionTitles[section]}">${contentTypes.filter(t => t.section === section && (t.is_active || t.code === post?.type))
      .filter(t => t.section !== 'surveys' || t.code === post?.type)
      .map(t => `<option value="${esc(t.code)}" ${v('type', 'event') === t.code ? 'selected' : ''}>${esc(t.title)}${t.is_active ? '' : ' · скрыт'}</option>`).join('')}</optgroup>`).join('');
  const fmtOpts = Object.entries(FORMATS)
    .map(([k, t]) => `<option value="${k}" ${v('format', 'offline') === k ? 'selected' : ''}>${esc(t)}</option>`)
    .join('');
  const cover = post ? fileUrl('posts', post.id, post.image) : null;

  // Режим отклика: анкета или внешняя ссылка. У поста может быть оба
  // (легаси) — тогда считаем по форме.
  const mode: 'form' | 'link' = post?.form ? 'form' : post?.external_link ? 'link' : 'form';
  const weight = post?.priority_weight ?? 0;

  el.innerHTML = `<h2>${id ? 'Редактировать пост' : 'Новый пост'}</h2>
  <form id="pf" class="form">
    <div class="fsec"><div class="fs-title">Основное</div>
      <label>Заголовок*<input name="title" required maxlength="200" value="${esc(v('title'))}" data-tip="Так пост увидят в ленте приложения" /></label>
      <div class="grid2">
        <label>Тип*<select name="type" id="ptype">${typeOpts}</select></label>
        <label>Формат<select name="format">${fmtOpts}</select></label>
      </div>
      <label>Автор*<select name="organization" id="porg">
        <option value="">— ФИО публикующего —</option>
        ${orgOpts}
      </select></label>
      <input name="author_name" id="pauthor" placeholder="Например: Иванов И. И." value="${esc(v('author_name'))}" style="display:${post?.organization ? 'none' : ''}" />
      <span class="hint" id="author-hint">Обычно автором указывают организацию; «ФИО публикующего» — для личных постов: имя подставится вместо названия организации.</span>
    </div>

    <div class="fsec"><div class="fs-title">Описание и обложка</div>
      <label>Описание (Markdown)<textarea name="description" rows="8">${esc(v('description'))}</textarea>
        <span class="hint">**жирный**, *курсив*, \`код\`, списки «- пункт», заголовки «# », цитаты «&gt; », ссылки [текст](https://…). Обычный текст тоже подойдёт.</span></label>
      <div class="preview card"><div class="muted">Предпросмотр:</div><div id="pv"></div></div>
      <label>Фото или афиша<input name="cover" type="file" accept=".jpg,.jpeg,.jfif,.png,.webp" /></label>
      <span class="hint">Перетащите фото сюда или выберите файл. Без обложки возьмём первое фото галереи. Если фотографий нет, приложение подберёт иллюстрацию.</span>
      <div id="cover-preview" class="photo-preview"></div>
      <label>Галерея — свои картинки в карточке (до 8; можно перетащить сразу несколько, они добавляются к выбранным)<input name="gallery" id="pgal" type="file" accept=".jpg,.jpeg,.jfif,.png,.webp" multiple /></label>
      <div id="gal-list" class="gal-list"></div>
      <span class="hint">В карточке можно открыть фото целиком и увеличить его.</span>
    </div>

    <div class="fsec"><div class="fs-title">Отклик — что произойдёт при нажатии кнопки в приложении</div>
      <div class="segment" id="seg">
        <button type="button" class="seg-btn${mode === 'form' ? ' on' : ''}" data-mode="form">${icon('clipboard', 16)} Анкета в приложении</button>
        <button type="button" class="seg-btn${mode === 'link' ? ' on' : ''}" data-mode="link">${icon('external', 16)} Внешняя ссылка</button>
      </div>
      <div id="resp-block"></div>
    </div>

    <div class="fsec"><div class="fs-title">Когда и для кого</div>
      <div class="grid2">
        <label>Начало события<input name="start_date" type="date" value="${dayValue(post?.start_date)}" /></label>
        <label>Конец (после — в архив)<input name="end_date" type="date" value="${dayValue(post?.end_date)}" /></label>
      </div>
      <div class="grid2">
        <fieldset><legend>Аудитория · для кого эта публикация</legend>
          <p class="hint">Пустое поле — для всех. Внутри поля достаточно одного совпадения; между полями должны совпасть все условия. В разделе «Все» материал остаётся доступен.</p>
          ${[['groups','Группы'],['departments','Кафедры'],['levels','Коды уровней обучения'],['courses','Курсы']].map(([key,label]) => `<label>${label}<input name="audience_${key}" value="${esc((post?.audience?.[key] ?? []).join(', '))}" placeholder="Через запятую" /></label>`).join('')}
        </fieldset>
        <label>Публикация: сразу или к нужному времени<input name="published_at" type="datetime-local" value="${datetimeValue(post?.published_at)}" />
          <span class="hint">Оставьте пустым — пост опубликуется сразу. Укажите будущее время — публикация случится сама.</span></label>
        <label>Теги (через запятую)<input name="tags" value="${esc((post?.tags ?? []).join(', '))}" placeholder="карьера, it" /></label>
      </div>
      <fieldset><legend>Кампусы (пусто = все)</legend>${checks('campuses', CAMPUSES, post?.campuses)}</fieldset>
      <fieldset><legend>Институты (пусто = все)</legend>${checks('institutes', institutes, post?.institutes)}</fieldset>
      <fieldset><legend>Уровни обучения (пусто = все)</legend>${checks('directions', levels, post?.directions)}</fieldset>
    </div>

    <div class="fsec"><div class="fs-title">Показ в ленте</div>
      <div class="featline">
        <label class="row-inline" style="margin:0"><input type="checkbox" name="is_featured" ${post?.is_featured ? 'checked' : ''} /> Закрепить сверху ленты</label>
        <div id="feat-block" class="feat-slider" style="display:${post?.is_featured ? '' : 'none'}">
          <input name="priority_weight" id="wrange" type="range" min="0" max="10" step="1" value="${Math.round(weight / 100)}" />
          <span class="hint" id="wval"></span>
        </div>
      </div>
    </div>

    <div class="row">
      <button class="btn btn-primary auto" type="submit" id="pf-pub">${icon('send', 18)} ${isOrgMember ? (id ? 'Сохранить и отправить на модерацию' : 'Отправить на модерацию') : id ? 'Сохранить' : 'Опубликовать'}</button>
      <button class="btn auto" type="button" id="pf-draft" data-tip="Сохранить как черновик — обязательны только заголовок и автор">${icon('archive', 18)} В черновики</button>
    </div>
    <div id="ferr" class="error"></div>
  </form>`;

  const formEl = document.getElementById('pf') as HTMLFormElement;
  const desc = formEl.elements.namedItem('description') as HTMLTextAreaElement;
  const pv = document.getElementById('pv')!;
  const updPrev = () => (pv.innerHTML = mdToHtml(desc.value));
  desc.oninput = updPrev;
  updPrev();

  // ---- ИИ-помощник: только подставляет значения в поля, ничего не сохраняет ----
  const applyAiPost = (data: Record<string, unknown>) => {
    const set = (name: string, val: unknown) => {
      const el = formEl.elements.namedItem(name) as HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement | null;
      if (el && val !== undefined && val !== null) (el as HTMLInputElement).value = String(val);
    };
    set('title', data.title);
    set('description', data.description);
    set('type', data.type);
    set('format', data.format);
    set('tags', Array.isArray(data.tags) ? data.tags.join(', ') : data.tags);
    set('start_date', data.start_date);
    set('end_date', data.end_date);
    set('external_link', data.external_link);
    if (typeof data.is_featured === 'boolean') {
      (formEl.elements.namedItem('is_featured') as HTMLInputElement).checked = data.is_featured;
      featCheck.onchange?.(new Event('change'));
    }
    if (typeof data.priority_weight === 'number') {
      wRange.value = String(Math.max(0, Math.min(10, Math.round(data.priority_weight / 100))));
      wRange.oninput?.(new Event('input'));
    }
    updPrev();
    el.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };
  // ИИ-помощник: панель вызывается кнопкой в шапке; сюда приходит готовый JSON.
  (window as unknown as { onaiapply?: (e: CustomEvent) => void }).onaiapply = (e) => {
    if (e.detail?.kind === 'post') applyAiPost(e.detail.data as Record<string, unknown>);
  };

  // ---- Галерея: существующие файлы + добавленные, с удалением ----
  // galNew — ещё не загруженные файлы (превью через blob: URL).
  let galleryKeep: string[] = post ? [...(post.gallery ?? [])] : [];
  let galNew: File[] = [];
  const galList = document.getElementById('gal-list')!;
  const preview = document.getElementById('cover-preview')!;
  const newUrl = (f: File) => URL.createObjectURL(f);
  const paintCover = () => {
    const file = coverInput.files?.[0];
    const src = file ? newUrl(file) : cover || galList.querySelector('img')?.src;
    preview.innerHTML = src ? `
      <div><img src="${esc(src)}" alt="" />Лента</div>
      <div><img src="${esc(src)}" alt="" />Карточка</div>` : '';
    if (file && src) preview.querySelector('img')!.onload = () => URL.revokeObjectURL(src);
  };
  const paintGallery = () => {
    for (const img of galList.querySelectorAll('img')) {
      if (img.src.startsWith('blob:')) URL.revokeObjectURL(img.src);
    }
    galList.innerHTML =
      galleryKeep
        .map(
          (name, i) => `
      <div class="gal-item">
        <img src="${esc(fileUrl('posts', post!.id, name) ?? '')}" alt="" />
        <button type="button" class="iconbtn danger" data-gal="${i}" title="Убрать из галереи">${icon('x', 14)}</button>
      </div>`,
        )
        .join('') +
      galNew
        .map(
          (f, i) => `
      <div class="gal-item">
        <img src="${esc(newUrl(f))}" alt="" />
        <span class="chip">новая</span>
        <button type="button" class="iconbtn danger" data-gnew="${i}" title="Убрать">${icon('x', 14)}</button>
      </div>`,
        )
        .join('');
    paintCover();
    galList.querySelectorAll<HTMLButtonElement>('[data-gal]').forEach((b) => {
      b.onclick = () => {
        galleryKeep.splice(+b.dataset.gal!, 1);
        paintGallery();
      };
    });
    galList.querySelectorAll<HTMLButtonElement>('[data-gnew]').forEach((b) => {
      b.onclick = () => {
        galNew.splice(+b.dataset.gnew!, 1);
        syncGalInput();
        paintGallery();
      };
    });
  };
  // Синхронизируем input.files с массивом galNew (driven и дропом, и пикером).
  const syncGalInput = () => {
    const dt = new DataTransfer();
    for (const f of galNew) dt.items.add(f);
    galInput.files = dt.files;
  };


  // ---- Drag&drop файлов: запасной путь, если окно выбора не открывается ----
  const coverInput = formEl.elements.namedItem('cover') as HTMLInputElement;
  coverInput.addEventListener('change', paintCover);
  if (post) paintGallery();
  const galInput = formEl.elements.namedItem('gallery') as HTMLInputElement;
  // Галерея — мультивыбор: новый дроп ДОБАВЛЯЕТ к уже выбранным (до 8 суммарно
  // с оставшимися старыми), а не затирает их. Обложка — одиночная, заменяется.
  const MAX_GAL = 8;
  const addGalFiles = (files: File[]) => {
    const fresh = files.filter((f) => {
      if (/\.(jpe?g|jfif|png|webp)$/i.test(f.name)) return true;
      toast(`«${f.name}» — не картинка (нужен jpg, png или webp)`, 'error');
      return false;
    });
    if (!fresh.length) return;
    const room = MAX_GAL - galleryKeep.length - galNew.length;
    if (room <= 0) {
      toast(`Галерея уже полная: 8 ${plural(MAX_GAL, 'картинка', 'картинки', 'картинок')}`, 'error');
      return;
    }
    const take = fresh.slice(0, room);
    if (take.length < fresh.length) toast(`Поместились только ${take.length} из ${fresh.length} — лимит 8 картинок`, 'error');
    galNew = [...galNew, ...take];
    syncGalInput();
    paintGallery();
    toast(`Добавлено ${take.length} ${plural(take.length, 'картинка', 'картинки', 'картинок')} — итого ${galleryKeep.length + galNew.length}`);
  };
  const accept = (inp: HTMLInputElement, files: FileList | File[]) => {
    const fresh = [...files].filter((f) => /\.(jpe?g|jfif|png|webp)$/i.test(f.name));
    if (!fresh.length) {
      toast('Это не картинка (нужен jpg, png или webp)', 'error');
      return;
    }
    if (inp === galInput) {
      addGalFiles(fresh);
    } else {
      const dt = new DataTransfer();
      dt.items.add(fresh[0]);
      inp.files = dt.files;
      paintCover();
      toast('Обложка выбрана');
    }
  };
  const dropZone = (inp: HTMLInputElement) => (ev: DragEvent) => {
    ev.preventDefault();
    ev.stopPropagation();
    if (ev.dataTransfer?.files.length) accept(inp, ev.dataTransfer.files);
  };
  for (const inp of [coverInput, galInput]) {
    inp.addEventListener('dragover', (ev) => {
      ev.preventDefault();
      inp.classList.add('drop-on');
    });
    inp.addEventListener('dragleave', () => inp.classList.remove('drop-on'));
    inp.addEventListener('drop', dropZone(inp));
  }
  // Ручной выбор (если окно выбора работает) — тоже добавляет в галерею.
  galInput.addEventListener('change', () => {
    const picked = [...(galInput.files ?? [])];
    if (picked.length) {
      addGalFiles(picked);
      // input.files уже пересинхронизируется внутри addGalFiles
    }
  });

  // ---- Автор: организация или ФИО ----
  const orgSel = document.getElementById('porg') as HTMLSelectElement;
  const authorInput = document.getElementById('pauthor') as HTMLInputElement;
  orgSel.onchange = () => {
    authorInput.style.display = orgSel.value ? 'none' : '';
    if (orgSel.value) authorInput.value = '';
  };

  // ---- Ползунок веса ----
  const wRange = document.getElementById('wrange') as HTMLInputElement;
  const wVal = document.getElementById('wval')!;
  const updW = () => {
    const n = +wRange.value;
    wVal.textContent = n === 0 ? 'обычное место в ленте' : n <= 3 ? `приоритет ${n}/10 — ниже середины` : n <= 7 ? `приоритет ${n}/10 — выше середины` : `приоритет ${n}/10 — самое верхнее`;
  };
  wRange.oninput = updW;
  updW();

  // ---- Приоритет: показываем ползунок только при галке ----
  const featCheck = formEl.elements.namedItem('is_featured') as HTMLInputElement;
  const featBlock = document.getElementById('feat-block')!;
  featCheck.onchange = () => {
    featBlock.style.display = featCheck.checked ? '' : 'none';
  };

  // ---- Сегмент отклика: анкета / внешняя ссылка ----
  let respMode: 'form' | 'link' = mode;
  const typeSel = document.getElementById('ptype') as HTMLSelectElement;
  const respBlock = document.getElementById('resp-block')!;
  const segBtns = document.querySelectorAll<HTMLButtonElement>('#seg .seg-btn');

  let issueQr = post?.issue_qr ?? false;
  const paintResp = () => {
    const isSurvey = contentTypes.some(t => t.code === typeSel.value && t.section === 'surveys');
    // Опрос → только анкета
    if (isSurvey && respMode === 'link') respMode = 'form';
    segBtns.forEach((b) => {
      b.classList.toggle('on', b.dataset.mode === respMode);
      if (isSurvey && b.dataset.mode === 'link') b.setAttribute('disabled', 'disabled');
      else b.removeAttribute('disabled');
    });
    if (respMode === 'form') {
      const formSelEl = document.getElementById('form_sel') as HTMLSelectElement | null;
      const current = formSelEl?.value ?? post?.form;
      const eligible = forms.filter(f => (f.kind === 'survey' || f.kind === 'anon_survey') === isSurvey &&
        (!f.instant_registration || contentTypes.some(t=>t.code===typeSel.value && t.section==='events')));
      const sel = eligible.find(f => f.id === current);
      respBlock.innerHTML = `
      <div class="callout" style="flex-direction:column;align-items:stretch;gap:10px">
        <span>${isSurvey ? icon('clipboard', 18) + ' <b>Опрос</b> — студент заполнит её прямо в приложении.' : icon('clipboard', 18) + ' Заявки требуют решения организатора. Регистрация сразу подтверждает участие.'}</span>
        <select id="form_sel">
          <option value="">${id || isOrgMember ? '— без анкеты —' : '— новая заявка с отбором (шаг 2) —'}</option>
          ${!id && !isOrgMember && contentTypes.some(t=>t.code===typeSel.value && t.section==='events')?'<option value="new-registration" '+(current==='new-registration'?'selected':'')+'>— новая регистрация (шаг 2) —</option>':''}
          ${eligible.map((f) => `<option value="${f.id}" ${sel?.id === f.id ? 'selected' : ''}>${isSurvey?'Опрос':f.instant_registration?'Регистрация':'Заявка'} · ${esc(f.title)}${f.is_active ? '' : ' (неактивна)'}</option>`).join('')}
        </select>
        ${sel && !sel.is_active ? `<span class="hint warn">Выбранная анкета неактивна: включите её в соответствующем разделе — иначе опрос в приложении не откроется.</span>` : ''}
      </div>`;
      const selEl = document.getElementById('form_sel') as HTMLSelectElement;

      if (sel?.instant_registration || current === 'new-registration') {
        selEl.insertAdjacentHTML('afterend',
          '<label><input id="issue-qr" type="checkbox"> Выдавать QR-билеты для входа</label>' +
          '<span class="hint">Только для новых регистраций. Выданные билеты останутся действительными.</span>');
        const qr = document.getElementById('issue-qr') as HTMLInputElement;
        qr.checked = issueQr;
        qr.onchange = () => { issueQr = qr.checked; };
      }
      selEl.onchange = paintResp;
    } else {
      respBlock.innerHTML = `
      <div class="callout">${icon('external', 18)}<span>Кнопка в приложении откроет <b>браузер</b> с внешней ссылкой (регистрация на стороннем сайте).</span></div>
      <label style="margin-top:10px">Ссылка<input name="external_link" type="url" placeholder="https://…" value="${esc(v('external_link'))}" /></label>`;
    }
  };

  segBtns.forEach((b) => {
    b.onclick = () => {
      respMode = b.dataset.mode as 'form' | 'link';
      paintResp();
    };
  });
  typeSel.onchange = paintResp;
  paintResp();

  // ---- Сохранение ----
  const save = async (asDraft: boolean) => {
    const err = document.getElementById('ferr')!;
    err.textContent = '';
    const fd = new FormData(formEl);
    const str = (k: string) => ((fd.get(k) as string) ?? '').trim();
    const multi = (k: string) => {
      const arr = fd.getAll(k) as string[];
      return arr.length ? arr : null;
    };
    const organization = str('organization');
    const author_name = str('author_name');
    const title = str('title');
    if (!title) {
      err.textContent = 'Укажите заголовок.';
      return;
    }
    if (!organization && !author_name) {
      err.textContent = 'Укажите автора: организацию или ФИО публикующего.';
      return;
    }

    // Отклик
    let formId: string | null = null;
    let external_link = '';
    if (respMode === 'form') {
      formId = (document.getElementById('form_sel') as HTMLSelectElement)?.value || null;
      const createTicket = formId==='new-registration';
      if(createTicket && !isOrgMember) formId = 'PENDING';
      // Новый пост с откликом-анкетой и без выбранной готовой анкеты:
      // переходим к этапу 2 — анкета создаётся там (renderPostFormQuestions).
      // Черновик-опрос можно сохранить и без анкеты, дозаполним позже.
      if (!asDraft && !id && !isOrgMember && !formId) {
        formId = 'PENDING';
      }
    } else {
      external_link = str('external_link') || '';
      if (!asDraft && !external_link) {
        err.textContent = 'Укажите внешнюю ссылку или переключите отклик на анкету.';
        return;
      }
    }

    const publishedAtRaw = str('published_at');
    // Сотрудник публикует только после модерации: кнопка — «отправить на
    // модерацию» (или черновик). Опубликованные статусы им недоступны.
    const status = isOrgMember ? (asDraft ? 'draft' : 'pending_review') : asDraft ? 'draft' : 'published';
    let published_at = fromDatetime(publishedAtRaw);
    if (status === 'published' && !published_at) published_at = fromDatetime(new Date().toISOString());

    const payload: Record<string, unknown> = {
      title,
      type: str('type'),
      format: str('format'),
      organization: isOrgMember && myOrg ? myOrg : organization,
      author_name: organization ? '' : author_name,
      description: desc.value,
      issue_qr: issueQr && !!document.getElementById("issue-qr"),
      form: formId && formId !== 'PENDING' ? formId : null,
      external_link,
      start_date: fromDay(str('start_date')),
      end_date: fromDay(str('end_date')),
      status,
      audience: Object.fromEntries(['groups', 'departments', 'levels', 'courses'].map(key => [key,
        str('audience_' + key).split(',').map(v => key === 'groups' ? v.trim().toUpperCase() : v.trim()).filter(Boolean)])),
      published_at: status === 'published' ? published_at : '',
      is_featured: isOrgMember ? false : (formEl.elements.namedItem('is_featured') as HTMLInputElement).checked,
      priority_weight: isOrgMember ? 0 : +wRange.value * 100,
      tags: str('tags') ? str('tags').split(',').map((t) => t.trim()).filter(Boolean) : null,
      campuses: multi('campuses'),
      institutes: multi('institutes'),
      directions: multi('directions'),
    };

    try {
      // Счётчики не трогаем: PATCH шлёт только перечисленные поля (guide §4.3).
      let recordId = id;
      if (id) {
        await pbUpdate('posts', id, payload);
      } else {
        (payload as Record<string, unknown>).post_id = await generatePostId();
        const created = await pbCreate<Post>('posts', payload);
        recordId = created.id;
      }

      // Обложка отдельным multipart-запросом — так надёжнее, чем смешивать с JSON.
      // Большие картинки (лимит PocketBase — 2 МБ) сжимаем на клиенте.
      const file = fd.get('cover') as File | null;
      if (file && file.size > 0) {
        const mf = new FormData();
        mf.append('image', await compressImage(file));
        await pbUpdate('posts', recordId!, mf);
      }

      // Галерея: multipart одним запросом — оставшиеся старые файлы (по именам)
      // + новые (galNew). Ничего не шлём, только если редактирование и ничего не менялось.
      if (id && (galleryKeep.length !== (post?.gallery ?? []).length || galNew.length)) {
        const gf = new FormData();
        for (const name of galleryKeep) gf.append('gallery', name);
        for (const f of galNew) gf.append('gallery', await compressImage(f));
        await pbUpdate('posts', recordId!, gf);
      } else if (!id && galNew.length) {
        const gf = new FormData();
        for (const f of galNew) gf.append('gallery', await compressImage(f));
        await pbUpdate('posts', recordId!, gf);
      }

      // Этап 2: новый пост с анкетой → сразу конструктор анкеты
      if (formId === 'PENDING' && recordId) {
        toast('Пост создан — теперь соберите анкету');
        location.hash = `#/post-form-questions?post=${recordId}&kind=${(document.getElementById("form_sel") as HTMLSelectElement)?.value==="new-registration"?"registration":"application"}`;
        return;
      }
      toast(asDraft ? 'Сохранено в черновики' : isOrgMember ? (id ? 'Изменения сохранены — отправлено на модерацию' : 'Отправлено на модерацию') : id ? 'Изменения сохранены' : 'Пост опубликован');
      location.hash = '#/posts';
    } catch (ex) {
      err.textContent = (ex as Error).message;
    }
  };

  formEl.onsubmit = (e) => {
    e.preventDefault();
    void save(false);
  };
  (document.getElementById('pf-draft') as HTMLButtonElement).onclick = () => void save(true);
}
