import { pbList } from '../pb';
import type { currentAdmin } from '../auth';
import type { Post } from '../types';
import { esc, emptyState, fmtDate } from '../ui';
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

// Главная-сводка: блоки-инструкции + реальные карточки консоли.
export async function renderHome(el: HTMLElement, me: ReturnType<typeof currentAdmin>) {
  el.innerHTML = `<div class="row-between"><h1>Главная</h1>
    ${me && (me.role === 'super' || me.role === 'super_admin' || me.role === 'administrator') ? `<a class="btn auto" href="#/home-editor">${icon('pencil', 16)} Настроить блоки</a>` : ''}</div>
    <div class="skel skel-row"></div>`;
  const [blocks, posts] = await Promise.all([
    pbList<Block>('home_blocks', { sort: 'sort_order' }),
    pbList<Post>('posts', { sort: '-published_at' }),
  ]);
  const visible = blocks.items.filter((b) => {
    if (!b.is_active) return false;
    if (!Array.isArray(b.roles) || b.roles.length === 0) return true;
    return !!me && (b.roles.includes(me.role) || (me.role === 'super' && b.roles.includes('super_admin')));
  });
  const recent = posts.items.slice(0, 5);
  const queue = posts.items.filter((p) => p.status === 'pending_review').length;
  const published = posts.items.filter((p) => p.status === 'published' && !p.end_date).length;

  el.innerHTML = `
    <div class="row-between"><h1>Главная</h1>
      ${me && (me.role === 'super' || me.role === 'super_admin' || me.role === 'administrator') ? `<a class="btn auto" href="#/home-editor">${icon('pencil', 16)} Настроить блоки</a>` : ''}</div>
    ${
      visible.length
        ? `<div class="home-grid">${visible
            .map(
              (b) => `<div class="card home-block">
                <h3>${icon(b.icon || 'info', 18)} ${esc(b.title)}</h3>
                <p>${esc(b.text ?? '')}</p>
                ${b.link ? `<a class="lnk" href="${esc(b.link)}">Перейти →</a>` : ''}
              </div>`,
            )
            .join('')}</div>`
        : emptyState('Пока нет блоков', 'Суперадмин или главный модератор может добавить их в разделе «Настроить блоки».')
    }
    <section class="home-live" data-ui>
      <div class="row-between"><h2>Карточки в работе</h2>
        <span class="muted">${queue} на модерации · ${published} в ленте</span></div>
      ${
        recent.length
          ? `<table class="tbl"><thead><tr><th>Карточка</th><th>Тип</th><th>Статус</th><th>Дата окончания</th></tr></thead><tbody>
              ${recent
                .map(
                  (p) => `<tr>
                    <td><a class="lnk" href="#/post?id=${p.id}">${esc(p.title)}</a></td>
                    <td class="muted">${esc(p.type === 'event' ? 'мероприятие' : p.type === 'vacancy' ? 'вакансия' : p.type === 'internship' ? 'стажировка' : p.type)}</td>
                    <td>${esc(p.status)}</td>
                    <td class="muted">${p.end_date ? fmtDate(p.end_date) : '—'}</td>
                  </tr>`,
                )
                .join('')}
            </tbody></table>`
          : emptyState('Карточек пока нет', 'Создайте первую кнопкой «Создать пост» в разделе «Посты».')
      }
    </section>`;
}
