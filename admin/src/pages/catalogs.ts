import { renderAcademicGroups } from './academic-groups';
import { renderContentTypes } from './content-types';
import { pbList, pbCreate, pbUpdate, pbDelete } from '../pb';
import type { CatalogItem } from '../types';
import { esc, skeletonTable, emptyState } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast, openMenu } from '../dialog';

// Справочники входного опроса приложения: институты, уровни, интересы.
// Приложение читает активные по sort_order — выключенный элемент просто
// исчезает из опроса (в заполненных профилях остаётся).
// Нюанс коллекций: id генерируется на клиенте (16 симв. [a-z0-9]),
// автогенерация на сервере выключена.

interface Cat {
  key: string;
  name: string;
  collection: string;
  title: string;
  sub: string;
  hasShort: boolean;
  hasCode: boolean;
}

const CATS: Cat[] = [
  {
    key: 'institutes',
    name: 'Институты',
    collection: 'institutes',
    title: 'Институты',
    sub: 'Сокращение используется в профиле, анкетах и справочнике групп.',
    hasShort: true,
    hasCode: true,
  },
  {
    key: 'levels',
    name: 'Уровни обучения',
    collection: 'levels',
    title: 'Уровни обучения',
    sub: 'Список для профиля, кодов групп и аудитории публикаций.',
    hasShort: false,
    hasCode: true,
  },
  {
    key: 'interests',
    name: 'Интересы',
    collection: 'interests',
    title: 'Интересы',
    sub: 'Шаг «Что вам интересно?» — теги профиля студента.',
    hasShort: false,
    hasCode: false,
  },
];

const ALPHA = 'abcdefghijklmnopqrstuvwxyz0123456789';
const genId = () => Array.from({ length: 15 }, () => ALPHA[Math.floor(Math.random() * ALPHA.length)]).join('');

export async function renderCatalogs(el: HTMLElement, tab = 'institutes', canManageHome = false) {
  if (tab === 'overview') {
    el.innerHTML = `
      <header class="settings-hero">
        <div><span class="eyebrow">НАСТРОЙКИ</span><h1>Настройки приложения</h1>
          <p>Профиль студента, публикации и главная витрина. Выберите, что хотите настроить.</p></div>
        <div class="settings-hero-mark">${icon('settings', 28)}</div>
      </header>
      <section class="settings-section"><div class="settings-section-title"><div><span class="eyebrow">ДЛЯ ПРОФИЛЯ</span><h2>Данные студента</h2></div><span>Варианты в профиле и рекомендациях</span></div>
        <div class="settings-grid settings-grid-three">
          <a class="settings-tile" href="#/catalogs?tab=institutes"><span class="settings-icon">${icon('building', 20)}</span><span class="settings-copy"><b>Институты</b><small>Название и аббревиатура</small></span>${icon('right', 16)}</a>
          <a class="settings-tile" href="#/catalogs?tab=levels"><span class="settings-icon">${icon('chart', 20)}</span><span class="settings-copy"><b>Уровни обучения</b><small>Бакалавриат, магистратура…</small></span>${icon('right', 16)}</a>
          <a class="settings-tile" href="#/catalogs?tab=interests"><span class="settings-icon">${icon('sparkle', 20)}</span><span class="settings-copy"><b>Интересы</b><small>Темы для профиля студента</small></span>${icon('right', 16)}</a>
          <a class="settings-tile" href="#/catalogs?tab=academic_groups"><span class="settings-icon">${icon('clipboard', 20)}</span><span class="settings-copy"><b>Учебные группы</b><small>Коды групп, направления и импорт CSV</small></span>${icon('right', 16)}</a>
        </div>
      </section>
      <section class="settings-section"><div class="settings-section-title"><div><span class="eyebrow">ДЛЯ ПУБЛИКАЦИЙ</span><h2>Структура каталога</h2></div><span>Как контент распределяется в приложении</span></div>
        <div class="settings-grid ${canManageHome ? 'settings-grid-three' : 'settings-grid-two'}">
          <a class="settings-tile" href="#/catalogs?tab=content_types"><span class="settings-icon">${icon('inbox', 20)}</span><span class="settings-copy"><b>Типы публикаций</b><small>Мероприятия, вакансии, опросы и разделы</small></span>${icon('right', 16)}</a>
          <a class="settings-tile" href="#/banners"><span class="settings-icon">${icon('flag', 20)}</span><span class="settings-copy"><b>Баннеры главной</b><small>Карусель и переходы из приложения</small></span>${icon('right', 16)}</a>
          ${canManageHome ? `<a class="settings-tile" href="#/home-editor"><span class="settings-icon">${icon('chart', 20)}</span><span class="settings-copy"><b>Блоки обзора</b><small>Подсказки на рабочей панели</small></span>${icon('right', 16)}</a>` : ''}
        </div>
      </section>
      <div class="settings-note">Кампусы, форматы и направления публикаций пока заданы в приложении как постоянные значения. Их нельзя менять здесь; управление ими потребует отдельного обновления приложения.</div>`;
    return;
  }
  if (tab === 'academic_groups') return renderAcademicGroups(el, canManageHome);
  if (tab === 'content_types') return renderContentTypes(el);
  const cat = CATS.find((c) => c.key === tab) ?? CATS[0];
  el.innerHTML = `<h2>Данные приложения</h2>${skeletonTable(3)}`;

  let rows: CatalogItem[] = [];
  try {
    rows = (await pbList<CatalogItem>(cat.collection, { sort: 'sort_order,-id' })).items;
  } catch (e) {
    el.innerHTML = `<h2>Данные приложения</h2><div class="error">${esc((e as Error).message)}</div>`;
    return;
  }

  let editing: string | null = null;
  let creating = false;

  const paint = () => {
    const cur = editing ? rows.find((r) => r.id === editing) : null;
    el.innerHTML = `
    <div class="settings-page-head"><a class="settings-back" href="#/catalogs">${icon('left', 15)} Настройки приложения</a>
      <div class="row-between"><div><span class="eyebrow">ДАННЫЕ СТУДЕНТА</span><h1>${cat.title}</h1></div>
      <button class="btn btn-primary auto" id="c-new">${icon('plus', 16)} Добавить</button></div></div>
    <div class="settings-tabs">${CATS.map((c) => `<a href="#/catalogs?tab=${c.key}" class="${c.key === cat.key ? 'on' : ''}">${c.name}</a>`).join('')}</div>
    <p class="muted">${cat.sub} Скрытые записи (${rows.filter((r) => !r.is_active).length}) в списках выбора не показываются.</p>
    ${
      rows.length === 0
        ? emptyState('Пусто', 'Добавьте первый элемент — он появится в опросе приложения.')
        : `<table class="tbl"><thead><tr><th></th><th>Название</th>${cat.hasShort ? '<th>Аббревиатура</th>' : ''}${cat.hasCode ? '<th>Код</th>' : ''}<th>В опросе</th><th></th></tr></thead><tbody>
        ${rows
          .map(
            (r, i) => `<tr data-row="${r.id}" class="${r.is_active ? '' : 'muted-row'}">
            <td class="grip" data-grip="${r.id}" title="Перетащите, чтобы изменить порядок">${icon('dots', 16)}</td>
            <td><b>${esc(r.title)}</b>${cat.key === 'interests' ? `<div class="muted">${esc(r.category || 'Общее')}</div>` : ''}</td>
            ${cat.hasShort ? `<td class="muted">${esc(r.short ?? '—')}</td>` : ''}
            ${cat.hasCode ? `<td class="muted" style="font-family:ui-monospace,Consolas,monospace;font-size:12px">${esc(r.code ?? '')}</td>` : ''}
            <td>${r.is_active ? '<span class="ok-chip">да</span>' : '<span class="muted">нет</span>'}</td>
            <td class="acts"><button class="iconbtn" data-menu="${r.id}" title="Действия">${icon('dots', 16)}</button></td>
          </tr>`,
          )
          .join('')}
      </tbody></table>`
    }
    ${
      creating || cur
        ? `<div class="card invite"><h3>${cur ? 'Изменить' : 'Новый элемент'}</h3>
      <div class="grid2">
        <label>Название*<input id="c-title" value="${esc(cur?.title ?? '')}" placeholder="Институт информационных технологий" /></label>
        ${cat.key === 'interests' ? `<label>Тема<input id="c-category" maxlength="80" value="${esc(cur?.category ?? '')}" placeholder="Например: Технологии, Карьера, Студенческая жизнь" /></label>` : ''}
        ${cat.hasShort ? `<label>Аббревиатура (на плитке)<input id="c-short" value="${esc(cur?.short ?? '')}" placeholder="ИИТ" /></label>` : ''}
        ${cat.hasCode ? `<label>Код (латиница)<input id="c-code" value="${esc(cur?.code ?? '')}" placeholder="IIT" style="font-family:ui-monospace,Consolas,monospace" /></label>` : ''}
        <label class="row-inline"><input id="c-active" type="checkbox" ${cur ? (cur.is_active ? 'checked' : '') : 'checked'} /> Показывать в приложении</label>
      </div>
      <div class="row">
        <button class="btn btn-primary auto" id="c-save">${icon('check', 16)} Сохранить</button>
        <button class="btn" id="c-reset">Отмена</button>
      </div>
      <div id="c-err" class="error"></div></div>`
        : ''
    }`;

    // ---- Порядок: drag&drop строк за грип ----
    let dragSrc: string | null = null;
    el.querySelectorAll<HTMLElement>('[data-grip]').forEach((grip) => {
      const row = grip.closest('tr') as HTMLElement;
      row.draggable = true;
      grip.addEventListener('mousedown', () => (row.draggable = true));
      row.addEventListener('dragstart', (e) => {
        dragSrc = row.dataset.row!;
        row.classList.add('dragging');
        (e as DragEvent).dataTransfer?.setData('text/plain', dragSrc);
      });
      row.addEventListener('dragend', () => {
        row.classList.remove('dragging');
        el.querySelectorAll('.drop-before').forEach((x) => x.classList.remove('drop-before'));
        dragSrc = null;
      });
      row.addEventListener('dragover', (e) => {
        e.preventDefault();
        if (row.dataset.row === dragSrc) return;
        row.classList.add('drop-before');
      });
      row.addEventListener('dragleave', () => row.classList.remove('drop-before'));
      row.addEventListener('drop', async (e) => {
        e.preventDefault();
        row.classList.remove('drop-before');
        const src = dragSrc ?? (e as DragEvent).dataTransfer?.getData('text/plain');
        if (!src || src === row.dataset.row) return;
        const from = rows.findIndex((r) => r.id === src);
        const to = rows.findIndex((r) => r.id === row.dataset.row);
        const [moved] = rows.splice(from, 1);
        rows.splice(to, 0, moved);
        try {
          await Promise.all(rows.map((r, i) => pbUpdate(cat.collection, r.id, { sort_order: (i + 1) * 10 })));
          toast('Порядок обновлён');
        } catch (er) {
          toast((er as Error).message, 'error');
        }
        paint();
      });
    });

    // ---- Меню строки ----
    el.querySelectorAll<HTMLButtonElement>('[data-menu]').forEach((b) => {
      b.onclick = (e) => {
        e.stopPropagation();
        const r = rows.find((x) => x.id === b.dataset.menu)!;
        openMenu(b, [
            {
              label: r.is_active ? 'Скрыть из приложения' : 'Показывать',
              icon: r.is_active ? 'unpublish' : 'send',
              action: async () => {
                try {
                  await pbUpdate(cat.collection, r.id, { is_active: !r.is_active });
                  toast(r.is_active ? 'Скрыто из опроса' : 'Снова показывается в опросе');
                  r.is_active = !r.is_active;
                  paint();
                } catch (er) {
                  toast((er as Error).message, 'error');
                }
              },
            },
            {
              label: 'Изменить',
              icon: 'pencil',
              action: () => {
                creating = false;
                editing = r.id;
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
                  title: 'Удалить элемент?',
                  message: `«${r.title}» исчезнет из опроса. Заполненные профили не пострадают.`,
                  confirmText: 'Удалить',
                  danger: true,
                });
                if (!ok) return;
                try {
                  await pbDelete(cat.collection, r.id);
                  toast('Удалено');
                  void renderCatalogs(el, cat.key);
                } catch (er) {
                  toast((er as Error).message, 'error');
                }
              },
            },
          ]);
      };
    });

    // ---- Форма ----
    document.getElementById('c-new')!.onclick = () => {
      editing = null;
      creating = true;
      paint();
      el.scrollIntoView({ behavior: 'smooth', block: 'end' });
    };
    const reset = document.getElementById('c-reset');
    if (reset)
      reset.onclick = () => {
        editing = null;
        creating = false;
        paint();
      };
    const save = document.getElementById('c-save');
    if (save)
      save.onclick = async () => {
        const err = document.getElementById('c-err')!;
        err.textContent = '';
        const title = (document.getElementById('c-title') as HTMLInputElement).value.trim();
        if (!title) {
          err.textContent = 'Укажите название.';
          return;
        }
        const payload: Record<string, unknown> = {
          title,
          is_active: (document.getElementById('c-active') as HTMLInputElement).checked,
        };
        if (cat.hasShort) payload.short = (document.getElementById('c-short') as HTMLInputElement).value.trim();
        if (cat.key === 'interests') payload.category = (document.getElementById('c-category') as HTMLInputElement).value.trim();
        if (cat.hasCode) payload.code = (document.getElementById('c-code') as HTMLInputElement).value.trim();
        try {
          if (editing) {
            await pbUpdate(cat.collection, editing, payload);
          } else {
            payload.id = genId();
            payload.sort_order = rows.length ? (rows[rows.length - 1].sort_order ?? 0) + 10 : 10;
            await pbCreate(cat.collection, payload);
          }
          toast('Изменения сохранены');
          void renderCatalogs(el, cat.key);
        } catch (e) {
          err.textContent = (e as Error).message;
        }
      };
  };

  paint();
}
