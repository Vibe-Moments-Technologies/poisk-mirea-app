import { pbList } from '../pb';
import type { currentAdmin } from '../auth';
import type { Post } from '../types';
import { esc, emptyState, fmtDate, stateBadge, safeWebUrl } from '../ui';
import { icon } from '../icons';

export interface Block {
  id: string;
  title: string;
  text: string;
  link: string;
  icon: string;
  roles: string[];
  sort_order: number;
  is_active: boolean;
}

const STAFF_ROLES = ['super', 'super_admin', 'administrator', 'moderator'];

export async function renderHome(el: HTMLElement, me: ReturnType<typeof currentAdmin>) {
  el.innerHTML = '<div class="dashboard-loading"><div class="skel skel-row"></div><div class="skel skel-row"></div></div>';
  const [postResult, blockResult] = await Promise.allSettled([
    pbList<Post>('posts', { sort: '-published_at' }),
    pbList<Block>('home_blocks', { sort: 'sort_order' }),
  ]);

  if (postResult.status === 'rejected') {
    el.innerHTML = `<header class="dashboard-head"><div><span class="eyebrow">РАБОЧЕЕ ПРОСТРАНСТВО</span><h1>Обзор</h1><p>Публикации и инструменты консоли в одном месте.</p></div></header><div class="dashboard-error">${icon('warning', 20)}<div><b>Не удалось загрузить публикации</b><p>${esc((postResult.reason as Error).message)}</p></div></div>`;
    return;
  }

  const posts = postResult.value.items;
  const isStaff = !!me && STAFF_ROLES.includes(me.role);
  const blocks = blockResult.status === 'fulfilled'
    ? blockResult.value.items.filter((b) => b.is_active && (!b.roles?.length || (!!me && (b.roles.includes(me.role) || (me.role === 'super' && b.roles.includes('super_admin'))))))
    : [];
  const queue = posts.filter((p) => p.status === 'pending_review' || p.status === 'reviewed_ready').length;
  const live = posts.filter((p) => p.status === 'published' && (!p.end_date || Date.parse(p.end_date) >= Date.now())).length;
  const drafts = posts.filter((p) => p.status === 'draft').length;
  const scheduled = posts.filter((p) => p.status === 'published' && p.published_at && Date.parse(p.published_at) > Date.now()).length;
  const shown = posts.slice(0, 5);
  const canManageHome = !!me && ['super', 'super_admin', 'administrator'].includes(me.role);
  const setupLink = canManageHome ? `<a class="dashboard-customize" href="#/home-editor">${icon('pencil', 15)} Настроить обзор</a>` : '';
  const quickActions = [
    { title: 'Создать публикацию', text: 'Мероприятие, вакансию или стажировку', href: '#/post-new', icon: 'plus', primary: true },
    ...(isStaff ? [{ title: 'Очередь модерации', text: `${queue} ${queue === 1 ? 'карточка ожидает' : 'карточек ожидают'} проверки`, href: '#/moderation', icon: 'eye', primary: false }] : []),
    { title: 'Заявки', text: 'Рассмотрение и решения', href: '#/applications', icon: 'inbox', primary: false },
    { title: 'Регистрации', text: 'Билеты и посещаемость', href: '#/registrations', icon: 'clipboard', primary: false },
    ...(isStaff ? [{ title: 'Опросы', text: 'Ответы и итоги', href: '#/surveys', icon: 'chart', primary: false }] : []),
    ...(isStaff ? [{ title: 'Настройки приложения', text: 'Профиль, группы и типы публикаций', href: '#/catalogs', icon: 'settings', primary: false }] : []),
  ];

  el.innerHTML = `
    <header class="dashboard-head">
      <div><span class="eyebrow">РАБОЧЕЕ ПРОСТРАНСТВО</span><h1>Обзор</h1><p>Всё важное для публикаций и работы с приложением — здесь.</p></div>
      <div class="dashboard-head-actions"><a class="btn btn-primary" href="#/post-new">${icon('plus', 16)} Создать публикацию</a>${setupLink}</div>
    </header>
    <section class="dashboard-metrics" aria-label="Сводка">
      <a class="metric-card metric-accent" href="#/posts"><span class="metric-icon">${icon('calendar', 18)}</span><strong>${postResult.value.totalItems}</strong><span>Всего карточек</span><small>В консоли</small></a>
      <a class="metric-card" href="#/posts"><span class="metric-icon">${icon('eye', 18)}</span><strong>${live}</strong><span>В приложении</span><small>Опубликованы и актуальны</small></a>
      <a class="metric-card" href="#/posts"><span class="metric-icon">${icon('pencil', 18)}</span><strong>${drafts}</strong><span>Черновики</span><small>${scheduled} ${scheduled === 1 ? 'запланирован' : 'запланировано'}</small></a>
      ${isStaff ? `<a class="metric-card ${queue ? 'metric-warning' : ''}" href="#/moderation"><span class="metric-icon">${icon('inbox', 18)}</span><strong>${queue}</strong><span>На проверке</span><small>${queue ? 'Откройте очередь модерации' : 'Очередь сейчас пуста'}</small></a>` : ''}
    </section>
    <div class="dashboard-columns">
      <section class="dashboard-panel dashboard-quick"><div class="dashboard-panel-head"><div><span class="eyebrow">БЫСТРЫЙ ДОСТУП</span><h2>Чем займёмся?</h2></div></div>
        <div class="quick-list">${quickActions.map((a) => `<a class="quick-action${a.primary ? ' quick-primary' : ''}" href="${a.href}"><span class="quick-icon">${icon(a.icon, 18)}</span><span><b>${a.title}</b><small>${a.text}</small></span>${icon('right', 16)}</a>`).join('')}</div>
      </section>
      <section class="dashboard-panel dashboard-recent"><div class="dashboard-panel-head"><div><span class="eyebrow">ПОСЛЕДНИЕ ИЗМЕНЕНИЯ</span><h2>Карточки</h2></div><a class="dashboard-link" href="#/posts">Все публикации ${icon('right', 14)}</a></div>
        ${shown.length ? `<div class="recent-list">${shown.map((p) => `<a class="recent-item" href="#/post?id=${encodeURIComponent(p.id)}"><span class="recent-dot recent-${esc(p.type)}">${icon(p.type === 'survey' ? 'chart' : p.type === 'vacancy' || p.type === 'internship' ? 'building' : 'calendar', 17)}</span><span class="recent-copy"><b>${esc(p.title)}</b><small>${esc(p.type || 'Публикация')} · ${fmtDate(p.published_at)}</small></span><span class="recent-status">${stateBadge(p)}</span>${icon('right', 15)}</a>`).join('')}</div>` : emptyState('Пока нет публикаций', 'Создайте первую карточку — она появится здесь.')}
      </section>
    </div>
    ${blocks.length ? `<section class="dashboard-panel dashboard-guides"><div class="dashboard-panel-head"><div><span class="eyebrow">ПОДСКАЗКИ</span><h2>Как устроена работа</h2></div></div><div class="dashboard-guide-grid">${blocks.map((b) => { const url = b.link.startsWith('#/') ? b.link : safeWebUrl(b.link); return `<article class="dashboard-guide"><span class="quick-icon">${icon(b.icon || 'info', 18)}</span><h3>${esc(b.title)}</h3><p>${esc(b.text ?? '')}</p>${url ? `<a class="dashboard-link" href="${esc(url)}"${url.startsWith('http') ? ' target="_blank" rel="noopener noreferrer"' : ''}>Открыть ${icon('right', 14)}</a>` : ''}</article>`; }).join('')}</div></section>` : ''}
    <footer class="dashboard-foot"><span>Поиск МИРЭА</span><span>Консоль редактора · ${new Date().getFullYear()}</span></footer>`;
}
