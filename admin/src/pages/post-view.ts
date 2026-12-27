import { domain, domains } from '../participation';
import { pb, pbList, fileUrl } from '../pb';
import type { Post, Form, FormResponse } from '../types';
import { POST_TYPES, LEGACY_POST_TYPES, FORMATS, ORG_TYPES, CAMPUSES, educationOptions } from '../catalogs';
import { loadContentTypes } from '../content-types';
import { esc, safeWebUrl, mdToHtml, fmtDayHuman, stateBadge, postState, skeletonTable } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast } from '../dialog';
import { postAction, ACTION_CONFIRM, type PostAction } from './posts';
import { currentAdmin } from '../auth';

const label = (arr: string[] | null, dict: { id: string; title?: string; short?: string }[]) =>
  arr && arr.length ? arr.map((x) => dict.find((d) => d.id === x)?.title ?? dict.find((d) => d.id === x)?.short ?? x).join(', ') : 'все';

// Карточка поста: слева «телефонный» мокап — как пост выглядит в приложении,
// справа — статистика и действия. Счётчики пишет мобильное приложение через
// серверный хук (metrics.pb.js), консоль их только читает.
export async function renderPostView(el: HTMLElement, id: string | null, back: () => void) {
  el.innerHTML = skeletonTable(4);
  if (!id) {
    el.innerHTML = '<div class="card"><div class="error">Не указан пост.</div></div>';
    return;
  }
  let p: Post;
  let institutes, levels;
  let responses = 0;
  let section = 'application';
  try {
    p = await pb<Post>(`/api/collections/posts/records/${id}?expand=organization`);
    [institutes, levels] = await Promise.all([
      educationOptions('institutes', p.institutes ?? []),
      educationOptions('levels', p.directions ?? []),
    ]);
    if (p.form) {
      const f=await pb<Form>('/api/collections/forms/records/'+p.form);
      const key=domain(f);
      section=key;
      const r = await pbList<FormResponse>(domains[key].table, { filter: `form="${p.form}"`+(key==='survey'?'':` && post="${p.id}"`), fields: 'id' });
      responses = r.totalItems;
    }
  } catch (e) {
    el.innerHTML = `<div class="card"><div class="error">${esc((e as Error).message)}</div>
      <button class="btn" id="back">← К списку</button></div>`;
    document.getElementById('back')!.onclick = back;
    return;
  }

  const org = p.expand?.organization;
  const isStaff = currentAdmin()?.isStaff === true;
  const typeTitles: Record<string, string> = {...LEGACY_POST_TYPES, ...POST_TYPES,
    ...Object.fromEntries((await loadContentTypes()).map(t => [t.code, t.title]))};
  const cover = fileUrl('posts', p.id, p.image);
  const st = postState(p);
  const appSees =
    st === 'active'
      ? 'Пост виден в приложении прямо сейчас.'
      : st === 'scheduled'
        ? `Появится в приложении ${fmtDayHuman(p.published_at)}.`
        : st === 'archived'
          ? 'Скрыт из приложения: дата окончания прошла, пост в архиве.'
          : st === 'withdrawn'
            ? 'Отозван: его организация была удалена. Верните пост в черновики и привяжите другую организацию.'
            : 'Скрыт из приложения: черновик.';
  const author = org?.name ?? p.author_name ?? '—';
  const externalUrl = safeWebUrl(p.external_link);
  const cta = p.form ? (section==='survey'?'Пройти опрос':section==='registration'?'Зарегистрироваться':'Подать заявку') : externalUrl ? 'Открыть ссылку' : 'Подробнее';

  el.innerHTML = `
    <div class="row-between">
      <button class="btn" id="back">← К списку</button>
      <div class="acts">
        <a class="iconbtn" title="Редактировать" href="#/post-edit?id=${p.id}">${icon('pencil')}</a>
        ${!isStaff ? '' : p.status === 'published'
          ? `<button class="iconbtn" title="Снять с публикации" data-act="unpub">${icon('unpublish')}</button>`
          : `<button class="iconbtn" title="Опубликовать" data-act="pub">${icon('send')}</button>`}
        ${!isStaff ? '' : st === 'archived'
          ? `<button class="iconbtn" title="Вернуть из архива" data-act="restore">${icon('restore')}</button>`
          : st === 'withdrawn'
            ? `<button class="iconbtn" title="Вернуть в черновики" data-act="revive">${icon('restore')}</button>`
            : st !== 'draft'
              ? `<button class="iconbtn" title="В архив" data-act="arch">${icon('archive')}</button>`
              : ''}
        ${isStaff ? `<button class="iconbtn danger" title="Удалить" data-act="del">${icon('trash')}</button>` : ''}
      </div>
    </div>
    <div class="pv-layout">
      <div class="pv-phone">
        <div class="pv-screen">
          <div class="pv-appbar">${icon('calendar', 16)}<span>Поиск МИРЭА</span><span class="pv-chip">${esc(typeTitles[p.type] ?? p.type)}</span></div>
          <div class="pv-card">
            <div class="pv-gal" id="pv-gal">
              ${cover ? `<img class="pv-cover" src="${esc(cover)}" alt="" />` : `<div class="pv-cover ph">${icon('calendar', 32)}</div>`}
            </div>
            <div class="pv-cardbody">
              <div class="pv-meta-line">${esc(author)}${p.is_featured ? ` · ${icon('star', 12)} приоритет` : ''}</div>
              <h3 class="pv-cardtitle">${esc(p.title)}</h3>
              ${p.start_date ? `<div class="pv-meta-line">${icon('calendar', 12)} ${fmtDayHuman(p.start_date)}${p.end_date ? ` — ${fmtDayHuman(p.end_date)}` : ''}</div>` : ''}
              <div class="pv-desc">${p.description ? mdToHtml(p.description) : '<p class="muted">Без описания</p>'}</div>
              ${(p.tags ?? []).length ? `<div class="chips">${p.tags!.map((t) => `<span class="chip">${esc(t)}</span>`).join('')}</div>` : ''}
              <div class="pv-cta">${cta}</div>
            </div>
          </div>
        </div>
        <p class="muted" style="text-align:center">Так пост выглядит в приложении</p>
      </div>
      <div class="pv-info">
        ${stateBadge(p)} ${p.post_id ? `<span class="pid">#${esc(p.post_id)}</span>` : ''}
        <h2 class="pv-h">${esc(p.title)}</h2>
        <p class="muted">${appSees}</p>
        <div class="statrow">
          <div class="stat">${icon('eye', 20)}<div><div class="stat-num">${p.views_count}</div><div class="stat-label">просмотров</div></div></div>
          <div class="stat">${icon('star', 20)}<div><div class="stat-num">${p.favorites_count}</div><div class="stat-label">в избранном</div></div></div>
          ${p.form ? `<div class="stat">${icon('clipboard', 20)}<div><div class="stat-num">${responses}</div><div class="stat-label">${section==='application'?'заявок':section==='registration'?'регистраций':'ответов'}</div></div></div>` : ''}
        </div>
        ${p.form ? `<a class="btn auto" href="#/form?id=${esc(p.form)}&section=${section}s&sub=answers">${icon('chart', 16)} ${section==='application'?'Рассмотреть заявки':section==='registration'?'Открыть список участников':'Посмотреть ответы'}</a>` : ''}
        <dl class="pv-dl">
          <dt>Автор</dt><dd>${esc(author)}${org ? ` (${esc(ORG_TYPES[org.type] ?? org.type)})` : ''}</dd>
          <dt>Тип</dt><dd>${esc(typeTitles[p.type] ?? p.type)} · ${esc(FORMATS[p.format] ?? p.format ?? '—')}</dd>
          <dt>Даты</dt><dd>${p.start_date ? `${fmtDayHuman(p.start_date)} — ${fmtDayHuman(p.end_date) || 'бессрочно'}` : '—'}</dd>
          <dt>Публикация</dt><dd>${p.published_at ? fmtDayHuman(p.published_at) : 'не публиковался'}</dd>
          ${externalUrl ? `<dt>Ссылка</dt><dd><a href="${esc(externalUrl)}" target="_blank" rel="noopener noreferrer">${esc(externalUrl)}</a></dd>` : ''}
          ${p.form ? '<dt>Отклик</dt><dd>'+cta+'</dd>' : ''}
          <dt>Кампусы</dt><dd>${esc(label(p.campuses, CAMPUSES))}</dd>
          <dt>Институты</dt><dd>${esc(label(p.institutes, institutes))}</dd>
          <dt>Уровни обучения</dt><dd>${esc(label(p.directions, levels))}</dd>
          ${org?.contact_email || org?.contact_phone ? `<dt>Контакты</dt><dd>${esc(org.contact_name ?? '')} ${esc(org.contact_email ?? '')} ${esc(org.contact_phone ?? '')}</dd>` : ''}
        </dl>
        <div class="error" id="pverr"></div>
      </div>
    </div>`;

  document.getElementById('back')!.onclick = back;

  // ---- Слайдер галереи в мокапе ----
  // Семантика: обложка — картинка ленты (сверху карточки), галерея — свои
  // картинки карточки. Обложка в галерею НЕ подмешивается. Если галереи нет —
  // приложение покажет обложку (см. гайд, раздел 6.1).
  const galHost = document.getElementById('pv-gal');
  const gal = (p.gallery ?? []).map((name) => fileUrl('posts', p.id, name)!).filter(Boolean);
  if (galHost && gal.length > 1) {
    let idx = 0;
    const paint = () => {
      galHost.innerHTML = `<img class="pv-cover" src="${esc(gal[idx])}" alt="" />
        <div class="pv-gal-dots">${gal.map((_, i) => `<i class="${i === idx ? 'on' : ''}"></i>`).join('')}</div>`;
    };
    paint();
    galHost.onclick = () => {
      idx = (idx + 1) % gal.length;
      paint();
    };
  }

  el.querySelectorAll<HTMLButtonElement>('[data-act]').forEach((b) => {
    b.onclick = async () => {
      const act = b.dataset.act as PostAction;
      const ok = await confirmDialog(ACTION_CONFIRM[act]);
      if (!ok) return;
      b.disabled = true;
      try {
        await postAction(act, p);
        toast('Готово');
        await renderPostView(el, id, back);
      } catch (e) {
        document.getElementById('pverr')!.textContent = (e as Error).message;
        b.disabled = false;
      }
    };
  });
}
