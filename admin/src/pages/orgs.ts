import { pbList, pbCreate, pbUpdate, pbDelete } from '../pb';
import type { Org, Post } from '../types';
import { ORG_TYPES } from '../catalogs';
import { esc, safeWebUrl, skeletonTable, emptyState, plural } from '../ui';
import { icon } from '../icons';
import { confirmDialog, toast, openMenu, closeMenu } from '../dialog';

const isSystem = (o: Org) => o.type === 'hidden' || o.type === 'system';

// Организации: CRUD + логотип-ссылка (url-поле). type=hidden — служебная
// организация: в приложении не видна, удалить нельзя (pb_hook защита).
export async function renderOrgs(el: HTMLElement, noHeader = false) {
  el.innerHTML = `${noHeader ? '' : '<div class="row-between"><h2>Организации</h2></div>'}${skeletonTable(4)}`;

  let orgs: Org[] = [];
  let counts = new Map<string, number>();
  try {
    const [o, p] = await Promise.all([pbList<Org>('organizations', { sort: 'name' }), pbList<Post>('posts', { fields: 'organization' })]);
    orgs = o.items;
    for (const post of p.items) counts.set(post.organization, (counts.get(post.organization) ?? 0) + 1);
  } catch (e) {
    el.innerHTML = `<div class="row-between"><h2>Организации</h2></div><div class="error">${esc((e as Error).message)}</div>`;
    return;
  }

  let editing: string | null = null;
  let creating = false;

  const paint = () => {
    const cur = editing ? orgs.find((o) => o.id === editing) : null;
    const showForm = creating || !!cur;
    el.innerHTML = `<div class="row-between">${noHeader ? `<span class="muted">${orgs.length} организаций</span>` : `<h2>Организации · ${orgs.length}</h2>`}
      <button class="btn btn-primary auto" id="o-new">${icon('plus', 16)} Добавить</button></div>
    ${
      orgs.length === 0
        ? emptyState('Организаций пока нет', 'Создайте первую — к ней будут привязываться посты.')
        : `<table class="tbl"><thead><tr><th></th><th>Организация</th><th>Тип</th><th style="text-align:right">Постов</th><th></th></tr></thead><tbody>
    ${orgs
      .map((o) => {
        const logo = safeWebUrl(o.logo_url);
        return `<tr>
        <td>${logo ? `<img class="thumb" src="${esc(logo)}" loading="lazy" alt="" onerror="this.style.visibility='hidden'" />` : `<div class="thumb empty">${icon('building', 20)}</div>`}</td>
        <td><b>${esc(o.name)}</b>${isSystem(o) ? ` <span class="st st-draft">служебная</span>` : ''}
          <div class="meta">${esc(o.contact_name ?? '')}${o.contact_email ? `<span class="sep">·</span>${esc(o.contact_email)}` : ''}${o.website ? `<span class="sep">·</span>${esc(o.website)}` : ''}</div></td>
        <td class="muted">${esc(ORG_TYPES[o.type] ?? o.type)}</td>
        <td class="count-nums">${counts.get(o.id) ?? 0}</td>
        <td><button class="iconbtn" title="Действия" data-menu="${o.id}" aria-label="Действия с организацией">${icon('dots')}</button></td></tr>`;
      })
      .join('')}
    </tbody></table>`
    }
    ${
      showForm
        ? `<div class="card invite">
      <h3>${cur ? 'Редактировать организацию' : 'Новая организация'}</h3>
      <div class="grid2">
        <label>Название*<input id="o-name" value="${esc(cur?.name ?? '')}" /></label>
        <label>Тип<select id="o-type">
          ${Object.entries(ORG_TYPES).map(([k, t]) => `<option value="${k}" ${cur?.type === k ? 'selected' : ''}>${esc(t)}</option>`).join('')}
        </select>
        ${cur && isSystem(cur) ? '<span class="hint">Служебная: скрыта в приложении, удаление запрещено.</span>' : ''}
        </label>
      </div>
      <label>Описание (HTML)<textarea id="o-desc" rows="3">${esc(cur?.description ?? '')}</textarea></label>
      <div class="grid2">
        <label>Сайт<input id="o-site" value="${esc(cur?.website ?? '')}" placeholder="https://…" /></label>
        <label>Почта<input id="o-mail" value="${esc(cur?.contact_email ?? '')}" /></label>
      </div>
      <div class="grid2">
        <label>Телефон<input id="o-phone" value="${esc(cur?.contact_phone ?? '')}" /></label>
        <label>Контактное лицо<input id="o-person" value="${esc(cur?.contact_name ?? '')}" /></label>
      </div>
      <label>Логотип (ссылка на картинку)<input id="o-logo" value="${esc(cur?.logo_url ?? '')}" placeholder="https://…/logo.png" /></label>
      <div class="row">
        <button class="btn btn-primary auto" id="o-save">${icon('check', 18)} Сохранить</button>
        <button class="btn" id="o-reset">Отмена</button>
      </div>
      <div id="o-err" class="error"></div>
    </div>`
        : ''
    }`;

    document.getElementById('o-new')!.onclick = () => {
      editing = null;
      creating = true;
      paint();
      el.scrollIntoView({ behavior: 'smooth', block: 'end' });
    };

    el.querySelectorAll<HTMLButtonElement>('[data-menu]').forEach((b) => {
      b.onclick = (e) => {
        e.stopPropagation();
        closeMenu();
        const o = orgs.find((x) => x.id === b.dataset.menu)!;
        openMenu(b, [
          {
            label: 'Редактировать',
            icon: 'pencil',
            action: () => {
              creating = false;
              editing = o.id;
              paint();
              el.scrollIntoView({ behavior: 'smooth', block: 'end' });
            },
          },
          ...(isSystem(o)
            ? []
            : [
                {
                  label: 'Удалить',
                  icon: 'trash',
                  danger: true,
                  action: async () => {
                    const n = counts.get(o.id) ?? 0;
                    const ok = await confirmDialog({
                      title: n > 0 ? `Удалить «${o.name}» и отозвать ${n} ${plural(n, 'пост', 'поста', 'постов')}?` : `Удалить организацию?`,
                      message:
                        n > 0
                          ? `У «${o.name}» ${n} ${plural(n, 'пост', 'поста', 'постов')}. Посты не удалятся: они будут сняты с публикации и попадут во вкладку «Отозванные» с автором «${o.name}».`
                          : `Организация будет удалена. Постов у неё нет.`,
                      confirmText: 'Удалить',
                      danger: true,
                    });
                    if (!ok) return;
                    try {
                      await pbDelete('organizations', o.id);
                      toast('Организация удалена, посты отозваны');
                      await renderOrgs(el);
                    } catch (er) {
                      toast((er as Error).message, 'error');
                    }
                  },
                },
              ]),
        ]);
      };
    });

    const reset = document.getElementById('o-reset');
    if (reset)
      reset.onclick = () => {
        editing = null;
        creating = false;
        paint();
      };

    const save = document.getElementById('o-save');
    if (save)
      save.onclick = async () => {
        const err = document.getElementById('o-err')!;
        err.textContent = '';
        const name = (document.getElementById('o-name') as HTMLInputElement).value.trim();
        if (!name) {
          err.textContent = 'Укажите название.';
          return;
        }
        const payload = {
          name,
          type: (document.getElementById('o-type') as HTMLSelectElement).value,
          description: (document.getElementById('o-desc') as HTMLTextAreaElement).value,
          website: (document.getElementById('o-site') as HTMLInputElement).value.trim(),
          contact_email: (document.getElementById('o-mail') as HTMLInputElement).value.trim(),
          contact_phone: (document.getElementById('o-phone') as HTMLInputElement).value.trim(),
          contact_name: (document.getElementById('o-person') as HTMLInputElement).value.trim(),
          logo_url: (document.getElementById('o-logo') as HTMLInputElement).value.trim(),
        };
        try {
          if (editing) await pbUpdate('organizations', editing, payload);
          else await pbCreate<Org>('organizations', payload);
          editing = null;
          creating = false;
          toast('Изменения сохранены');
          await renderOrgs(el);
        } catch (e) {
          err.textContent = (e as Error).message;
        }
      };
  };

  paint();
}
