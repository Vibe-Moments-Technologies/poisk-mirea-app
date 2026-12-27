import { pbList, pbCreate, pbUpdate, pbDelete, fileUrl } from '../pb';
import type { Banner, Post, Form } from '../types';
import { esc, skeletonTable, emptyState, compressImage } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast, openMenu, closeMenu } from '../dialog';

// Баннеры главной («Актуальное»): порядок задаётся перетаскиванием карточек —
// числовой sort_order пересчитывается автоматически (10, 20, 30…).
// Лимиты текста повторяют приложение: заголовок 2 строки (~60 зн. на строку),
// подзаголовок 1 строка (~46 зн.) — в превью видна обрезка «…».

const TITLE_MAX = 60; // знаков на строку; на карточке 2 строки
const SUBTITLE_MAX = 46;

const clip = (s: string, max: number) => (s.length > max ? s.slice(0, max) + '…' : s);

// Превью-карточка баннера: как в приложении (картинка + градиент + текст снизу)
function bannerCard(b: Banner, i: number, n: number, drag: boolean): string {
  const img = fileUrl('spotlight_banners', b.id, b.image);
  return `
  <div class="bcard${drag ? ' draggable' : ''}${b.is_active ? '' : ' inactive'}" data-card="${b.id}" ${drag ? 'draggable="true"' : ''} title="Клик — меню, перетаскивание — порядок">
    ${drag ? `<div class="bcard-grip" title="Перетащите, чтобы изменить порядок">${icon('dots')}</div>` : ''}
    <div class="bcard-media">
      ${img ? `<img src="${esc(img)}" loading="lazy" alt="" />` : `<div class="bcard-placeholder">${icon('flag', 24)}</div>`}
      <div class="bcard-veil"></div>
      <div class="bcard-text">
        <div class="bcard-title">${esc(b.title)}</div>
        ${b.subtitle ? `<div class="bcard-sub">${esc(b.subtitle)}</div>` : ''}
      </div>
    </div>
    <div class="bcard-foot">
      <span class="muted">${b.is_active ? `№${i + 1} из ${n}` : 'скрыт'}</span>
      ${b.link_post ? `<span class="pid">#${esc(b.link_post)}</span>` : b.link_url ? `<span class="badge">${esc(clip(b.link_url.replace(/^https?:\/\//, ''), 24))}</span>` : ''}
    </div>
  </div>`;
}

export async function renderBanners(el: HTMLElement) {
  el.innerHTML = `<div class="row-between"><h2>Баннеры</h2></div>${skeletonTable(3)}`;

  let rows: Banner[] = [];
  try {
    rows = (await pbList<Banner>('spotlight_banners', { sort: 'sort_order' })).items;
  } catch (e) {
    el.innerHTML = `<div class="row-between"><h2>Баннеры</h2></div><div class="error">${esc((e as Error).message)}</div>`;
    return;
  }

  let editing: string | null = null;
  let creating = false;
  let dragSrc: string | null = null;

  const paint = () => {
    const cur = editing ? rows.find((b) => b.id === editing) : null;
    const showForm = creating || !!cur;
    el.innerHTML = `<div class="row-between"><h2>Баннеры · ${rows.length}</h2>
      <button class="btn btn-primary auto" id="b-new">${icon('plus', 16)} Добавить</button></div>
    <p class="muted">Слайды карусели «Актуальное» на главном экране приложения. Порядок меняется перетаскиванием карточек, клик по карточке открывает меню. Скрытые баннеры в приложении не показываются.</p>
    ${
      rows.length === 0
        ? emptyState('Баннеров пока нет', 'Создайте первый — он появится в карусели на главном экране приложения.')
        : `<div class="bgrid" id="bgrid">${rows.map((b, i) => bannerCard(b, i, rows.length, true)).join('')}</div>`
    }
    ${
      showForm
        ? `<div class="card invite">
      <h3>${cur ? 'Редактировать баннер' : 'Новый баннер'}</h3>
      <div class="grid2">
        <label>Заголовок (на карточке — до 2 строк)<input id="b-title" maxlength="120" value="${esc(cur?.title ?? '')}" />
          <span class="hint" id="b-title-cnt"></span></label>
        <label>Подзаголовок (1 строка)<input id="b-subtitle" maxlength="80" value="${esc(cur?.subtitle ?? '')}" />
          <span class="hint" id="b-sub-cnt"></span></label>
      </div>
      <label>Ссылка при нажатии<input id="b-link" value="${esc(cur?.link_form ? '#F:' + cur.link_form : cur?.link_post ? '#' + cur.link_post : cur?.link_url ?? '')}" placeholder="#A7K2Q9, #F:9AQ5UY или https://…" />
        <span class="hint"><code>#ID</code> — откроет карточку поста, <code>#F:ID</code> — сразу анкету или опрос (#ID анкеты видно в разделе «Заявки и опросы»); обычная ссылка откроется в браузере.</span></label>
      <label class="row-inline"><input id="b-active" type="checkbox" ${cur ? (cur.is_active ? 'checked' : '') : 'checked'} /> Показывать в приложении</label>
      <label>Картинка — можно перетащить файл сюда<input id="b-image" type="file" accept=".jpg,.jpeg,.jfif,.png,.webp" /></label>
      <div class="row">
        <button class="btn btn-primary auto" id="b-save">${icon('check', 18)} Сохранить</button>
        <button class="btn" id="b-reset">Отмена</button>
      </div>
      <div id="b-err" class="error"></div>
    </div>`
        : ''
    }`;

    // ---- Порядок: drag&drop карточек ----
    const grid = document.getElementById('bgrid');
    if (grid) {
      grid.querySelectorAll<HTMLElement>('[data-card]').forEach((card) => {
        card.addEventListener('dragstart', (e) => {
          dragSrc = card.dataset.card!;
          card.classList.add('dragging');
          (e as DragEvent).dataTransfer?.setData('text/plain', dragSrc);
        });
        card.addEventListener('dragend', () => {
          card.classList.remove('dragging');
          grid.querySelectorAll('.drop-before').forEach((x) => x.classList.remove('drop-before'));
          dragSrc = null;
        });
        card.addEventListener('dragover', (e) => {
          e.preventDefault();
          if (card.dataset.card === dragSrc) return;
          card.classList.add('drop-before');
        });
        card.addEventListener('dragleave', () => card.classList.remove('drop-before'));
        card.addEventListener('drop', async (e) => {
          e.preventDefault();
          card.classList.remove('drop-before');
          const src = dragSrc ?? (e as DragEvent).dataTransfer?.getData('text/plain');
          const dst = card.dataset.card!;
          if (!src || src === dst) return;
          const from = rows.findIndex((b) => b.id === src);
          const to = rows.findIndex((b) => b.id === dst);
          const [moved] = rows.splice(from, 1);
          rows.splice(to, 0, moved);
          try {
            await Promise.all(rows.map((b, i) => pbUpdate('spotlight_banners', b.id, { sort_order: (i + 1) * 10 })));
            toast('Порядок обновлён');
          } catch (er) {
            toast((er as Error).message, 'error');
          }
          paint();
        });
      });
    }

    // Кебаб-грип и клик по карточке открывают меню карточки.
    // Меню было НА элементе-карточке: openMenu закрывается по клику вне
    // — а сам клик по грипу всплывал и сразу закрывал. Фикс: меню открываем
    // после цикла клика (setTimeout 0) и стоп-пропагация на грипе.
    const openCardMenu = (anchor: HTMLElement, b: Banner) => {
      closeMenu();
      setTimeout(() => openMenu(anchor, [
        {
          label: b.is_active ? 'Скрыть из приложения' : 'Показывать',
          icon: b.is_active ? 'unpublish' : 'send',
          action: async () => {
            try {
              await pbUpdate('spotlight_banners', b.id, { is_active: !b.is_active });
              toast(b.is_active ? 'Баннер скрыт' : 'Баннер показывается');
              await renderBanners(el);
            } catch (er) {
              toast((er as Error).message, 'error');
            }
          },
        },
        {
          label: 'Редактировать',
          icon: 'pencil',
          action: () => {
            creating = false;
            editing = b.id;
            paint();
            el.scrollIntoView({ behavior: 'smooth', block: 'end' });
          },
        },
        {
          label: 'Удалить',
          icon: 'trash',
          danger: true,
          action: async () => {
            const ok = await confirmDialog({
              title: 'Удалить баннер?',
              message: `«${clip(b.title, 40)}» исчезнет из карусели приложения.`,
              confirmText: 'Удалить',
              danger: true,
            });
            if (!ok) return;
            try {
              await pbDelete('spotlight_banners', b.id);
              toast('Баннер удалён');
              await renderBanners(el);
            } catch (er) {
              toast((er as Error).message, 'error');
            }
          },
        },
      ]), 0);
    };

    // Грип — это и есть кебаб: клик открывает меню (с стоп-пропагацией,
    // чтобы глобальный click-закрыватель меню не сработал раньше).
    el.querySelectorAll<HTMLElement>('.bcard-grip').forEach((grip) => {
      grip.addEventListener('click', (e) => {
        e.stopPropagation();
        const b = rows.find((x) => x.id === (grip.closest('[data-card]') as HTMLElement).dataset.card)!;
        if (creating) return;
        openCardMenu(grip, b);
      });
    });
    // Клик по карточке (не по грипу) — тоже меню
    el.querySelectorAll<HTMLElement>('[data-card]').forEach((card) => {
      card.addEventListener('click', (e) => {
        if ((e.target as HTMLElement).closest('.bcard-grip')) return;
        const b = rows.find((x) => x.id === card.dataset.card)!;
        if (editing === b.id || creating) return;
        openCardMenu(card, b);
      });
    });

    // ---- Форма ----
    document.getElementById('b-new')!.onclick = () => {
      editing = null;
      creating = true;
      paint();
      el.scrollIntoView({ behavior: 'smooth', block: 'end' });
    };

    const reset = document.getElementById('b-reset');
    if (reset)
      reset.onclick = () => {
        editing = null;
        creating = false;
        paint();
      };

    const titleInput = document.getElementById('b-title') as HTMLInputElement | null;
    const subInput = document.getElementById('b-subtitle') as HTMLInputElement | null;
    const titleCnt = document.getElementById('b-title-cnt');
    const subCnt = document.getElementById('b-sub-cnt');
    const updCnt = () => {
      if (titleInput && titleCnt) {
        titleCnt.textContent = `${titleInput.value.length} зн. — ${titleInput.value.length > TITLE_MAX * 2 ? 'лишнее обрежется' : 'помещается на карточке'}`;
        titleCnt.classList.toggle('warn', titleInput.value.length > TITLE_MAX * 2);
      }
      if (subInput && subCnt) {
        subCnt.textContent = `${subInput.value.length} зн. — ${subInput.value.length > SUBTITLE_MAX ? 'обрежется с «…»' : 'помещается'}`;
        subCnt.classList.toggle('warn', subInput.value.length > SUBTITLE_MAX);
      }
    };
    if (titleInput) titleInput.oninput = updCnt;
    if (subInput) subInput.oninput = updCnt;
    updCnt();

    // ---- Drag&drop картинки баннера (запасной путь, если окно выбора не открывается) ----
    const bImg = document.getElementById('b-image') as HTMLInputElement | null;
    if (bImg) {
      bImg.addEventListener('dragover', (ev) => {
        ev.preventDefault();
        bImg.classList.add('drop-on');
      });
      bImg.addEventListener('dragleave', () => bImg.classList.remove('drop-on'));
      bImg.addEventListener('drop', (ev) => {
        ev.preventDefault();
        ev.stopPropagation();
        bImg.classList.remove('drop-on');
        const files = [...(ev.dataTransfer?.files ?? [])].filter((f) => /\.(jpe?g|jfif|png|webp)$/i.test(f.name));
        if (!files.length) return;
        const dt = new DataTransfer();
        for (const f of files) dt.items.add(f);
        bImg.files = dt.files;
        toast('Картинка выбрана');
      });
    }

    const save = document.getElementById('b-save');
    if (save)
      save.onclick = async () => {
        const err = document.getElementById('b-err')!;
        err.textContent = '';
        const title = (document.getElementById('b-title') as HTMLInputElement).value.trim();
        if (!title) {
          err.textContent = 'Укажите заголовок.';
          return;
        }
        // Один ввод: «#F:ID» → анкета/опрос, «#ID» → пост, иначе — внешний URL.
        const raw = (document.getElementById('b-link') as HTMLInputElement).value.trim();
        let link_post = '';
        let link_form = '';
        let link_url = '';
        if (raw.toUpperCase().startsWith('#F:')) {
          link_form = raw.slice(3).toUpperCase().replace(/[^A-Z0-9]/g, '');
          if (link_form) {
            const found = await pbList<Form>('surveys', { filter: `form_id="${link_form}"`, fields: 'id,title,kind', perPage: '1' });
            if (found.items.length && !['survey','anon_survey'].includes(found.items[0].kind ?? '')) {
              err.textContent = 'Для заявки укажите номер публикации. Прямые ссылки доступны только для опросов.';
              return;
            }
            if (!found.items.length) {
              err.textContent = `Анкеты с номером #F:${link_form} не существует — проверьте ID в разделе «Анкеты».`;
              return;
            }
          }
        } else if (raw.startsWith('#')) {
          link_post = raw.slice(1).toUpperCase().replace(/[^A-Z0-9]/g, '');
          if (link_post) {
            const found = await pbList<Post>('posts', { filter: `post_id="${link_post}"`, fields: 'id,title', perPage: '1' });
            if (!found.items.length) {
              // вдруг это ID анкеты без префикса? Подскажем формат.
              const maybeForm = await pbList<Form>('surveys', { filter: `form_id="${link_post}"`, fields: 'id,title', perPage: '1' });
              err.textContent = maybeForm.items.length
                ? `#${link_post} — это анкета. Для ссылки на неё пишите #F:${link_post}.`
                : `Поста с номером #${link_post} не существует — проверьте #ID в разделе «Посты».`;
              return;
            }
          }
        } else if (raw) {
          link_url = raw;
          if (!/^https?:\/\//i.test(link_url)) {
            err.textContent = 'Внешняя ссылка должна начинаться с https:// (или укажите #ID поста / #F:ID анкеты).';
            return;
          }
        }
        const payload = {
          title,
          subtitle: (document.getElementById('b-subtitle') as HTMLInputElement).value.trim(),
          link_post,
          link_form,
          link_url,
          sort_order: rows.length ? (rows[rows.length - 1].sort_order ?? 0) + 10 : 10,
          is_active: (document.getElementById('b-active') as HTMLInputElement).checked,
        };
        try {
          let rid = editing;
          if (rid) {
            await pbUpdate('spotlight_banners', rid, payload);
          } else {
            rid = (await pbCreate<Banner>('spotlight_banners', payload)).id;
          }
          const file = (document.getElementById('b-image') as HTMLInputElement).files?.[0];
          if (file) {
            const mf = new FormData();
            mf.append('image', await compressImage(file));
            await pbUpdate('spotlight_banners', rid, mf);
          }
          editing = null;
          creating = false;
          toast('Изменения сохранены');
          await renderBanners(el);
        } catch (e) {
          err.textContent = (e as Error).message;
        }
      };
  };

  paint();

  // ИИ-помощник: панель вызывается кнопкой в шапке; JSON приходит событием.
  (window as unknown as { onaiapply?: (e: CustomEvent) => void }).onaiapply = (e) => {
    if (e.detail?.kind !== 'banner') return;
    const d = e.detail.data as { title?: string; subtitle?: string; link_hint?: string };
    const title = document.getElementById('b-title') as HTMLInputElement | null;
    const sub = document.getElementById('b-subtitle') as HTMLInputElement | null;
    const link = document.getElementById('b-link') as HTMLInputElement | null;
    if (title && d.title) title.value = String(d.title);
    if (sub && d.subtitle) sub.value = String(d.subtitle);
    if (link && d.link_hint) link.value = String(d.link_hint);
    title?.dispatchEvent(new Event('input'));
    sub?.dispatchEvent(new Event('input'));
    toast('Поля баннера заполнены — проверьте и сохраните вручную');
  };
}
