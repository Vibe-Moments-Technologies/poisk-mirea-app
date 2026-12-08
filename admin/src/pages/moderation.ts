import { pbList, pbUpdate } from '../pb';
import type { Post } from '../types';
import { esc, emptyState, plural } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast } from '../dialog';
import { currentAdmin } from '../auth';

// Очередь модерации: pending_review на проверку + rejected/withdrawn с причинами.
// Проверяют moderator/administrator/super; публикации — автор (см. roles.pb.js).
export async function renderModeration(el: HTMLElement) {
  const me = currentAdmin();
  const isReviewer = !!me?.isStaff; // moderator не может вернуть/снять
  el.innerHTML = `<h2>Модерация</h2>${'<div class="skel skel-row"></div>'.repeat(4)}`;
  // ВНИМАНИЕ: у posts НЕТ системных created/updated — sort=-updated даёт 400.
  const posts = await pbList<Post>('posts', {
    filter: `status = 'pending_review' || status = 'reviewed_ready'`,
    sort: '-published_at',
    expand: 'organization,author',
  });
  const decided = await pbList<Post>('posts', {
    filter: `status = 'rejected' || status = 'withdrawn'`,
    sort: '-published_at',
    expand: 'organization,author',
  });

  const orgOf = (p: Post) => p.expand?.organization?.name ?? p.author_name ?? '—';
  const authorOf = (p: Post) => p.expand?.author?.name ?? p.author_name ?? '—';

  const card = (p: Post, decidedCard = false) => `
    <div class="card mod-card" data-id="${p.id}">
      <div class="row-between">
        <div>
          <b>${esc(p.title)}</b>
          <div class="meta">${icon('building', 12)} ${esc(orgOf(p))} · ${icon('eye', 12)} ${esc(authorOf(p))}${p.post_id ? ` · <span class="pid">#${esc(p.post_id)}</span>` : ''}</div>
        </div>
        <span class="st st-${p.status}">${p.status === 'pending_review' ? 'на модерации' : p.status === 'rejected' ? 'отклонён' : 'снят'}</span>
      </div>
      ${p.description ? `<p class="mod-desc">${esc(p.description.slice(0, 220))}${p.description.length > 220 ? '…' : ''}</p>` : ''}
      ${p.moderation_note ? `<div class="note">Причина: ${esc(p.moderation_note)}</div>` : ''}
      <div class="row" style="margin-top:10px">
        ${
          decidedCard
            ? ''
            : isReviewer
              ? `<button class="btn btn-primary" data-act="approve" data-id="${p.id}">Одобрить и опубликовать</button>
                 <button class="btn" data-act="reject" data-id="${p.id}">${icon('x', 14)} Отклонить</button>
                 <button class="btn" data-act="return" data-id="${p.id}">${icon('restore', 14)} Вернуть автору</button>`
              : `<span class="muted">Проверка — у модераторов; вы видите карточку.</span>`
        }
        <a class="btn auto" href="#/post?id=${p.id}" style="margin-left:auto">${icon('eye', 14)} Открыть</a>
      </div>
    </div>`;

  el.innerHTML = `
    <div class="row-between"><h2>Модерация</h2>
      <span class="muted">${posts.totalItems} ${plural(posts.totalItems, 'карточка', 'карточки', 'карточек')} в очереди</span></div>
    ${
      posts.items.length
        ? `<div class="mod-list">${posts.items.map((p) => card(p)).join('')}</div>`
        : emptyState('Очередь пуста', 'Новых карточек на проверку нет.')
    }
    ${
      decided.items.length
        ? `<h3 class="sec" style="margin-top:22px">Недавние решения</h3><div class="mod-list">${decided.items.map((p) => card(p, true)).join('')}</div>`
        : ''
    }
    <div id="mdlg"></div>`;

  const host = document.getElementById('mdlg')!;
  el.querySelectorAll<HTMLButtonElement>('[data-act]').forEach((b) => {
    b.onclick = async () => {
      const id = b.dataset.id!;
      const act = b.dataset.act;
      if (act === 'approve' || act === 'return') {
        try {
          await pbUpdate('posts', id, { status: act === 'approve' ? 'published' : 'draft' });
          toast(act === 'approve' ? 'Опубликовано' : 'Возвращено автору на доработку');
          await renderModeration(el);
        } catch (e) {
          toast((e as Error).message, 'error');
        }
        return;
      }
      // reject: спросим причину
      host.innerHTML = `
        <div class="dlg-overlay"><div class="dlg" role="dialog" aria-modal="true">
          <div class="dlg-title">Отклонить карточку</div>
          <label>Причина (увидит автор)<textarea id="md-note" rows="3" placeholder="Например: не хватает описания и даты мероприятия"></textarea></label>
          <div class="dlg-actions">
            <button class="btn" id="md-cancel">Отмена</button>
            <button class="btn btn-danger" id="md-ok">Отклонить</button>
          </div></div></div>`;
      (host.querySelector('#md-cancel') as HTMLButtonElement).onclick = () => (host.innerHTML = '');
      (host.querySelector('#md-ok') as HTMLButtonElement).onclick = async () => {
        const note = (host.querySelector('#md-note') as HTMLTextAreaElement).value.trim();
        if (!note) {
          toast('Укажите причину отказа', 'error');
          return;
        }
        try {
          await pbUpdate('posts', id, { status: 'rejected', moderation_note: note });
          (host.innerHTML = '');
          toast('Карточка отклонена');
          await renderModeration(el);
        } catch (e) {
          toast((e as Error).message, 'error');
        }
      };
    };
  });
}
