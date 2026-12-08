import { pb, pbOrg, pbList } from '../pb';
import type { Org } from '../types';
import { esc, skeletonTable } from '../ui';
import { icon } from '../icons';
import { toast } from '../dialog';
import { currentAdmin } from '../auth';
import { renderOrgs } from './orgs';
import { renderMembers } from './members';

// Раздел «Организации»:
//   супер/гл.модератор: список организаций → переход внутрь (вкладки),
//   начальник: сразу профиль своей организации с теми же вкладками.
export async function renderOrgSection(el: HTMLElement, tab: string, orgId?: string) {
  const me = currentAdmin();
  const isChief = me?.role === 'org_admin';
  const selected = isChief ? pbOrg() : orgId || '';

  if (selected) {
    return renderOrgDetail(el, selected, tab, isChief);
  }

  // Staff: список организаций + подсказка о переходе.
  el.innerHTML = `
    <div class="row-between"><h2>Организации</h2></div>
    <div class="note">Выберите организацию, чтобы открыть её настройки, AI API и сотрудников.</div>
    <div id="org-list"></div>`;
  await renderOrgs(document.getElementById('org-list')!, true);
  // Ссылки-переходы добавим поверх строк: клик по названию строки.
  const list = document.getElementById('org-list')!;
  const orgs = (await pbList<Org>('organizations', { sort: 'name' })).items;
  list.querySelectorAll<HTMLElement>('tbody tr').forEach((row, i) => {
    const name = row.querySelector('b')?.textContent ?? '';
    row.style.cursor = 'pointer';
    row.title = 'Открыть организацию: ' + name;
    row.onclick = (e) => {
      if ((e.target as HTMLElement).closest('button, .iconbtn, input')) return;
      const org = orgs[i];
      if (org) location.hash = `#/orgs?id=${org.id}&tab=settings`;
    };
  });
}

// Внутри одной организации: вкладки.
async function renderOrgDetail(el: HTMLElement, orgId: string, tab: string, isChief: boolean) {
  const tabs = [
    { id: 'settings', title: 'Настройки' },
    { id: 'ai', title: 'AI API' },
    { id: 'members', title: 'Сотрудники' },
  ];
  const cur = tabs.some((t) => t.id === tab) ? tab : 'settings';
  el.innerHTML = `
    <div class="row-between"><h2>${isChief ? 'Моя организация' : 'Организация'}</h2>
      ${isChief ? '' : `<button class="btn" id="org-back">${icon('restore', 16)} К списку</button>`}</div>
    <div class="tabs" id="org-tabs">
      ${tabs.map((t) => `<button class="tab${t.id === cur ? ' on' : ''}" data-orgtab="${t.id}">${esc(t.title)}</button>`).join('')}
    </div>
    <div id="org-body"></div>`;
  document.getElementById('org-back')?.addEventListener('click', () => { location.hash = '#/orgs'; });
  el.querySelectorAll<HTMLButtonElement>('[data-orgtab]').forEach((b) => {
    b.onclick = () => {
      location.hash = `#/orgs?id=${orgId}&tab=${b.dataset.orgtab}`;
    };
  });
  const body = document.getElementById('org-body')!;
  if (cur === 'members') await renderMembers(body, true, orgId);
  else if (cur === 'ai') await renderAiSettings(body, orgId, isChief);
  else await renderOrgSettings(body, orgId);
}

async function renderOrgSettings(el: HTMLElement, orgId: string) {
  el.innerHTML = skeletonTable(3);
  let org: Org;
  try {
    org = await pb<Org>(`/api/collections/organizations/records/${orgId}`);
  } catch (e) {
    el.innerHTML = `<div class="card"><div class="error">${esc((e as Error).message)}</div></div>`;
    return;
  }
  el.innerHTML = `
    <div class="card">
      <h3>Карточка организации</h3>
      <p class="muted">Эти данные видят студенты в приложении рядом с постами.</p>
      <form id="osf" class="form">
        <label>Название*<input id="os-name" value="${esc(org.name)}" /></label>
        <label>Описание<textarea id="os-desc" rows="3">${esc(org.description ?? '')}</textarea></label>
        <div class="grid2">
          <label>Сайт<input id="os-site" value="${esc(org.website ?? '')}" placeholder="https://…" /></label>
          <label>Почта<input id="os-mail" value="${esc(org.contact_email ?? '')}" /></label>
        </div>
        <div class="grid2">
          <label>Телефон<input id="os-phone" value="${esc(org.contact_phone ?? '')}" /></label>
          <label>Контактное лицо<input id="os-person" value="${esc(org.contact_name ?? '')}" /></label>
        </div>
        <label>Логотип (ссылка на картинку)<input id="os-logo" value="${esc(org.logo_url ?? '')}" placeholder="https://…/logo.png" /></label>
        <button class="btn btn-primary auto" type="submit">${icon('check', 16)} Сохранить</button>
        <div id="os-err" class="error"></div>
      </form>
    </div>`;
  (document.getElementById('osf') as HTMLFormElement).onsubmit = async (e) => {
    e.preventDefault();
    const err = document.getElementById('os-err')!;
    err.textContent = '';
    const name = (document.getElementById('os-name') as HTMLInputElement).value.trim();
    if (!name) { err.textContent = 'Укажите название.'; return; }
    try {
      await pb(`/api/collections/organizations/records/${orgId}`, {
        method: 'PATCH',
        body: {
          name,
          description: (document.getElementById('os-desc') as HTMLTextAreaElement).value,
          website: (document.getElementById('os-site') as HTMLInputElement).value.trim(),
          contact_email: (document.getElementById('os-mail') as HTMLInputElement).value.trim(),
          contact_phone: (document.getElementById('os-phone') as HTMLInputElement).value.trim(),
          contact_name: (document.getElementById('os-person') as HTMLInputElement).value.trim(),
          logo_url: (document.getElementById('os-logo') as HTMLInputElement).value.trim(),
        },
      });
      toast('Настройки сохранены');
    } catch (e2) {
      err.textContent = (e2 as Error).message;
    }
  };
}

async function renderAiSettings(el: HTMLElement, orgId: string, isChief: boolean) {
  el.innerHTML = skeletonTable(2);
  const org = await pb<Org>(`/api/collections/organizations/records/${orgId}`);
  const cfg = org.ai_config ?? {};
  el.innerHTML = `
    <div class="card">
      <h3>AI API организации</h3>
      <p class="muted">Общий OpenAI-совместимый доступ. При блокировке сотрудники не смогут менять личный ключ и будут использовать этот.</p>
      <div class="form">
        <label>Base URL<input id="ai-url" value="${esc(cfg.baseUrl ?? '')}" placeholder="https://api.openai.com/v1" /></label>
        <label>API key<input id="ai-key" type="password" value="${esc(cfg.apiKey ?? '')}" placeholder="sk-…" /></label>
        <label>Модель<input id="ai-model" value="${esc(cfg.model ?? '')}" placeholder="gpt-4o-mini" /></label>
        <label class="row-inline"><input id="ai-lock" type="checkbox" ${org.ai_locked ? 'checked' : ''} /> Заблокировать личные AI-настройки сотрудников</label>
        <button class="btn btn-primary auto" id="ai-save">${icon('check', 16)} Сохранить</button>
        <div id="ai-err" class="error"></div>
      </div>
    </div>`;
  document.getElementById('ai-save')!.onclick = async () => {
    const err = document.getElementById('ai-err')!;
    err.textContent = '';
    const next = {
      baseUrl: (document.getElementById('ai-url') as HTMLInputElement).value.trim(),
      apiKey: (document.getElementById('ai-key') as HTMLInputElement).value.trim(),
      model: (document.getElementById('ai-model') as HTMLInputElement).value.trim(),
    };
    if (!next.baseUrl || !next.apiKey || !next.model) { err.textContent = 'Заполните Base URL, ключ и модель.'; return; }
    try {
      await pb(`/api/collections/organizations/records/${orgId}`, {
        method: 'PATCH', body: { ai_config: next, ai_locked: (document.getElementById('ai-lock') as HTMLInputElement).checked },
      });
      toast('AI-настройки организации сохранены');
    } catch (e) { err.textContent = (e as Error).message; }
  };
}
