import { pbList, pbUpdate, pbDelete, fileUrl, pbDate } from '../pb';
import type { Post, Org, Form } from '../types';
import { POST_TYPES, LEGACY_POST_TYPES } from '../catalogs';
import { loadContentTypes } from '../content-types';
import { esc, stateBadge, postState, skeletonTable, emptyState, datesCell } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast, openMenu, closeMenu } from '../dialog';
import { currentAdmin } from '../auth';

type Tab = 'active' | 'scheduled' | 'draft' | 'archived' | 'withdrawn' | 'all' | 'pending_review' | 'reviewed_ready' | 'rejected';

// Действия над постом — общие для списка и карточки просмотра.
export type PostAction = 'pub' | 'unpub' | 'arch' | 'restore' | 'revive' | 'del' | 'sendmod';

export async function postAction(act: PostAction, r: Post): Promise<void> {
  if (act === 'del') {
    await pbDelete('posts', r.id);
  } else if (act === 'sendmod') {
    // Отправка на модерацию: дальше решает модераторская служба.
    await pbUpdate('posts', r.id, { status: 'pending_review' });
  } else if (act === 'pub') {
    const past = !r.published_at || Date.parse(r.published_at) <= Date.now();
    await pbUpdate('posts', r.id, { status: 'published', ...(past && !r.published_at ? { published_at: pbDate(new Date()) } : {}) });
  } else if (act === 'unpub') {
    await pbUpdate('posts', r.id, { status: 'draft' });
  } else if (act === 'arch') {
    await pbUpdate('posts', r.id, { end_date: pbDate(new Date(Date.now() - 86400000)) });
  } else if (act === 'revive') {
    // Отозванный (withdrawn) пост возвращаем в черновики: организация была
    // отвязана при удалении — пост нужно отредактировать и привязать новую.
    await pbUpdate('posts', r.id, { status: 'draft' });
  } else {
    await pbUpdate('posts', r.id, { end_date: '' });
  }
}

export const ACTION_CONFIRM: Record<PostAction, { title: string; message: string; confirmText: string; danger?: boolean }> = {
  del: { title: 'Удалить пост?', message: 'Пост будет удалён навсегда вместе с обложкой.', confirmText: 'Удалить', danger: true },
  sendmod: { title: 'Отправить на модерацию?', message: 'Карточку проверит модераторская служба. После одобрения модератор опубликует пост.', confirmText: 'Отправить' },
  pub: { title: 'Опубликовать пост?', message: 'Пост появится в приложении, если дата публикации не назначена на будущее.', confirmText: 'Опубликовать' },
  unpub: { title: 'Снять с публикации?', message: 'Пост исчезнет из приложения и вернётся в черновики.', confirmText: 'Снять' },
  arch: { title: 'Отправить в архив?', message: 'Пост скроется из приложения, но останется в базе. Вернуть его можно в любой момент.', confirmText: 'В архив' },
  restore: { title: 'Вернуть из архива?', message: 'Дата окончания будет очищена, и пост снова появится в приложении.', confirmText: 'Вернуть' },
  revive: { title: 'Вернуть отозванный пост?', message: 'Пост станет черновиком. Его организация была удалена, поэтому привяжите новую через редактирование.', confirmText: 'В черновики' },
};

const TABS: { id: Tab; title: string }[] = [
  { id: 'active', title: 'Актуальные' },
  { id: 'scheduled', title: 'Отложенные' },
  { id: 'draft', title: 'Черновики' },
  { id: 'archived', title: 'Архив' },
  { id: 'withdrawn', title: 'Отозванные' },
  { id: 'all', title: 'Все' },
];

// Уникальный #ID поста: A-Z0-9 без похожих символов. Генерирует консоль
// при создании (серверный хук в v0.28 ломал запись — см. org-delete.pb.js).
const ID_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export async function generatePostId(): Promise<string> {
  const existing = new Set((await pbList<Post>('posts', { fields: 'post_id' })).items.map((p) => p.post_id).filter(Boolean));
  for (let attempt = 0; attempt < 50; attempt++) {
    let s = '';
    for (let i = 0; i < 6; i++) s += ID_ALPHABET[Math.floor(Math.random() * ID_ALPHABET.length)];
    if (!existing.has(s)) return s;
  }
  return 'P' + Date.now().toString(36).toUpperCase().slice(-5);
}

// Публичный #ID анкеты — тот же алфавит (для баннеров и шаринга опросов).
export async function generateFormId(): Promise<string> {
  const existing = new Set((await pbList<Form>('forms', { fields: 'form_id' })).items.map((f) => f.form_id).filter(Boolean));
  for (let attempt = 0; attempt < 50; attempt++) {
    let s = '';
    for (let i = 0; i < 6; i++) s = s + ID_ALPHABET[Math.floor(Math.random() * ID_ALPHABET.length)];
    if (!existing.has(s)) return s;
  }
  return 'F' + Date.now().toString(36).toUpperCase().slice(-5);
}

// Список постов: вкладки по производному статусу + фильтры. Всё клиентом —
// записей десятки, серверный фильтр дороже по коду, чем по сети.
export async function renderPosts(el: HTMLElement) {
  const me = currentAdmin();
  const isOrg = !!me?.isOrg;
  el.innerHTML = `<div class="row-between"><h2>${isOrg ? 'Мои посты' : 'Посты'}</h2>
      <a class="btn btn-primary auto" href="#/post-new">${icon('plus', 16)} Создать пост</a></div>
    ${skeletonTable(6)}`;

  let posts: Post[] = [];
  let orgs: Org[] = [];
  try {
    const [p, o] = await Promise.all([
      pbList<Post>('posts', { expand: 'organization,author', sort: '-published_at' }),
      pbList<Org>('organizations', { sort: 'name' }),
    ]);
    posts = p.items;
    orgs = o.items;
  } catch (e) {
    el.innerHTML = `<div class="row-between"><h2>Посты</h2></div><div class="error">${esc((e as Error).message)}</div>`;
    return;
  }
  const contentTypes = await loadContentTypes();
  const typeTitles: Record<string, string> = {...LEGACY_POST_TYPES, ...POST_TYPES,
    ...Object.fromEntries(contentTypes.map(t => [t.code, t.title]))};

  // Вкладки сотрудников: статусы модерации видны, архивных манипуляций меньше.
  const tabs = isOrg
    ? [
        { id: 'active', title: 'В ленте' },
        { id: 'pending_review', title: 'На модерации' },
        { id: 'reviewed_ready', title: 'Одобрены' },
        { id: 'rejected', title: 'Отклонённые' },
        { id: 'draft', title: 'Черновики' },
        { id: 'all', title: 'Все' },
      ]
    : TABS;

  el.innerHTML = `<div class="row-between"><h2>${isOrg ? 'Мои посты' : 'Посты'}</h2>
      <a class="btn btn-primary auto" href="#/post-new">${icon('plus', 16)} Создать пост</a></div>
    <div class="tabs" id="tabs">${tabs.map((t, i) => `<button data-tab="${t.id}" class="${i === 0 ? 'on' : ''}">${t.title}</button>`).join('')}</div>
    <div class="filterbar">
      <input id="pq" type="search" placeholder="Поиск по заголовку…" />
      <select id="pt"><option value="">Все типы</option>
        ${Object.entries(typeTitles).map(([k, v]) => `<option value="${esc(k)}">${esc(v)}</option>`).join('')}</select>
      ${isOrg ? '' : `<select id="po"><option value="">Все организации</option>
        ${orgs.map((o) => `<option value="${o.id}">${esc(o.name)}</option>`).join('')}</select>`}
      <span class="count" id="count"></span>
    </div>
    <div id="rows"></div>`;

  let tab: Tab = (isOrg ? 'active' : 'active') as Tab;

  const runAction = async (act: PostAction, r: Post) => {
    if (!(await confirmDialog(ACTION_CONFIRM[act]))) return;
    try {
      await postAction(act, r);
      toast('Готово');
    } catch (e) {
      toast((e as Error).message, 'error');
    }
    await renderPosts(el);
  };

  const paint = () => {
    const qv = ((document.getElementById('pq') as HTMLInputElement).value || '').toLowerCase();
    const tv = (document.getElementById('pt') as HTMLSelectElement).value;
    const ovEl = document.getElementById('po') as HTMLSelectElement | null;
    const ov = ovEl ? ovEl.value : '';

    const rows = posts.filter((r) => {
      // Для сотрудников статусные вкладки — по сырому status, не по датам.
      const st = isOrg ? r.status : postState(r);
      if (tab !== 'all' && st !== tab) return false;
      if (qv && !r.title.toLowerCase().includes(qv)) return false;
      if (tv && r.type !== tv) return false;
      if (ov && r.organization !== ov) return false;
      return true;
    });

    const noun =
      tab === 'all'
        ? 'постов'
        : tab === 'archived'
          ? 'в архиве'
          : tab === 'draft'
            ? 'черновиков'
            : tab === 'scheduled'
              ? 'отложено'
              : tab === 'withdrawn'
                ? 'отозвано'
                : tab === 'pending_review'
                  ? 'на модерации'
                  : tab === 'reviewed_ready'
                    ? 'одобрено'
                    : tab === 'rejected'
                      ? 'отклонено'
                      : 'актуальных';
    document.getElementById('count')!.textContent = `${rows.length} ${noun}`;

    document.getElementById('rows')!.innerHTML =
      rows.length === 0
        ? emptyState('Здесь пока пусто', 'Поменяйте вкладку или фильтры — либо создайте первый пост.')
        : `<table class="tbl"><thead><tr><th></th><th>Заголовок</th><th>Тип</th><th>Статус</th><th>Даты</th><th style="text-align:right">Статистика</th><th></th></tr></thead><tbody>
      ${rows
        .map((r) => {
          const img = fileUrl('posts', r.id, r.image);
          return `<tr>
        <td>${img ? `<img class="thumb" src="${esc(img)}" loading="lazy" alt="" />` : `<div class="thumb empty">${icon('calendar', 20)}</div>`}</td>
        <td><a class="ptitle lnk" href="#/post?id=${r.id}">${esc(r.title)}</a>
          <div class="meta">
            ${r.post_id ? `<span class="pid">#${esc(r.post_id)}</span>` : ''}${esc(r.expand?.organization?.name ?? r.author_name ?? '—')}${r.is_featured ? `<span class="sep">·</span>${icon('star', 12)}<b>${r.priority_weight}</b>` : ''}${r.form ? `<span class="sep">·</span>${icon('clipboard', 12)}анкета` : ''}
          </div></td>
        <td class="muted">${esc(typeTitles[r.type] ?? r.type)}</td>
        <td>${stateBadge(r)}</td>
        <td>${datesCell(r)}</td>
        <td class="nums"><span class="stats"><span class="stat-i">${icon('eye', 16)}${r.views_count}</span><span class="stat-i">${icon('star', 16)}${r.favorites_count}</span></span></td>
        <td><button class="iconbtn" title="Действия" data-menu="${r.id}" aria-label="Действия с постом">${icon('dots')}</button></td>
      </tr>`;
        })
        .join('')}
      </tbody></table>`;

    el.querySelectorAll<HTMLButtonElement>('#rows [data-menu]').forEach((b) => {
      b.onclick = (e) => {
        e.stopPropagation();
        closeMenu();
        const r = posts.find((x) => x.id === b.dataset.menu)!;
        const st = postState(r);
        // Меню сотрудника организации: только разрешённые хуком переходы.
        if (isOrg) {
          const canPublish = false;
          const items = [
            { label: 'Предпросмотр', icon: 'eye', action: () => { location.hash = `#/post?id=${r.id}`; } },
            { label: 'Редактировать', icon: 'pencil', action: () => { location.hash = `#/post-edit?id=${r.id}`; } },
            ...(r.form
              ? [{ label: 'Анкета и ответы', icon: 'clipboard', action: () => { location.hash = `#/form?id=${r.form}`; } }]
              : []),
            ...(r.status === 'draft' || r.status === 'rejected' || r.status === 'withdrawn'
              ? [{ label: 'Отправить на модерацию', icon: 'send', action: () => runAction('sendmod' as PostAction, r) }]
              : []),
            ...(r.status === 'reviewed_ready' && canPublish
              ? [{ label: 'Опубликовать', icon: 'send', action: () => runAction('pub', r) }]
              : []),
            ...(r.status === 'pending_review'
              ? [{ label: 'Вернуть в черновики', icon: 'restore', action: () => runAction('unpub', r) }]
              : []),
            ...(me?.role === 'org_admin' ? [{ label: 'Удалить', icon: 'trash', danger: true, action: () => runAction('del', r) }] : []),
          ];
          openMenu(b, items);
          return;
        }
        openMenu(b, [
          { label: 'Предпросмотр', icon: 'eye', action: () => { location.hash = `#/post?id=${r.id}`; } },
          { label: 'Редактировать', icon: 'pencil', action: () => { location.hash = `#/post-edit?id=${r.id}`; } },
          ...(st === 'withdrawn'
            ? [{ label: 'Вернуть в черновики', icon: 'restore', action: () => runAction('revive', r) }]
            : [
                ...(r.status === 'published'
                  ? [{ label: 'Снять с публикации', icon: 'unpublish', action: () => runAction('unpub', r) }]
                  : [{ label: 'Опубликовать', icon: 'send', action: () => runAction('pub', r) }]),
                ...(st === 'archived'
                  ? [{ label: 'Вернуть из архива', icon: 'restore', action: () => runAction('restore', r) }]
                  : st === 'active' || st === 'scheduled'
                    ? [{ label: 'В архив', icon: 'archive', action: () => runAction('arch', r) }]
                    : []),
              ]),
          { label: 'Удалить', icon: 'trash', danger: true, action: () => runAction('del', r) },
        ]);
      };
    });
  };

  document.querySelectorAll<HTMLButtonElement>('#tabs [data-tab]').forEach((b) => {
    b.onclick = () => {
      tab = b.dataset.tab as Tab;
      document.querySelectorAll('#tabs [data-tab]').forEach((x) => x.classList.toggle('on', x === b));
      paint();
    };
  });
  (document.getElementById('pq') as HTMLInputElement).oninput = paint;
  (document.getElementById('pt') as HTMLSelectElement).onchange = paint;
  (document.getElementById('po') as HTMLSelectElement).onchange = paint;
  paint();
}
