import { pbLogin, pbMustChange } from './pb';
import { currentAdmin } from './auth';
import { renderPosts } from './pages/posts';
import { renderPostForm } from './pages/post-form';
import { renderPostView } from './pages/post-view';
import { renderOrgs } from './pages/orgs';
import { renderOrgSection } from './pages/org-section';
import { mountAiButton } from './ai-global';
import { renderHome } from './pages/home';
import { renderHomeEditor } from './pages/home-editor';
import { renderBanners } from './pages/banners';
import { renderForms, renderFormPage, renderPostFormQuestions } from './pages/forms';
import { renderCatalogs } from './pages/catalogs';
import { renderModeration } from './pages/moderation';
import { renderProfile } from './pages/profile';
import { renderUserCard } from './usercard';
import { esc } from './ui';
import { icon } from './icons';
import './styles.css';

const app = document.getElementById('app')!;

// ---------- Тема: авто / светлая / тёмная ----------
// Применяем ДО первого рендера, чтобы не было светлой вспышки при загрузке.
export type ThemeMode = 'auto' | 'light' | 'dark';
const THEME_KEY = 'theme_mode';
const mq = window.matchMedia('(prefers-color-scheme: dark)');
export function applyTheme(mode: ThemeMode) {
  const dark = mode === 'dark' || (mode === 'auto' && mq.matches);
  document.documentElement.dataset.theme = dark ? 'dark' : 'light';
}
export function themeMode(): ThemeMode {
  return (localStorage.getItem(THEME_KEY) as ThemeMode) || 'auto';
}
mq.addEventListener('change', () => applyTheme(themeMode()));
applyTheme(themeMode());

function showFatal(msg: string) {
  if (document.querySelector('.fatal')) return;
  const d = document.createElement('div');
  d.className = 'fatal';
  d.textContent = 'Ошибка: ' + msg;
  document.body.appendChild(d);
}
window.addEventListener('error', (e) => showFatal(e.message));
window.addEventListener('unhandledrejection', (e) => {
  const r = e.reason as Error | null;
  showFatal(r?.message ?? String(e.reason));
});

// Четыре раздела: всё управление контентом держит один администратор PocketBase.
const ROUTES: { hash: string; title: string; ic: string }[] = [
  { hash: '#/posts', title: 'Посты', ic: 'calendar' },
  { hash: '#/orgs', title: 'Организации', ic: 'building' },
  { hash: '#/banners', title: 'Баннеры', ic: 'flag' },
  { hash: '#/forms', title: 'Анкеты', ic: 'clipboard' },
  { hash: '#/catalogs', title: 'Справочники', ic: 'inbox' },
];

// Микро-гайд для нового пользователя: показываем один раз на списке постов.
const GUIDE_KEY = 'guide_seen_v1';
function renderGuide(page: HTMLElement) {
  if (localStorage.getItem(GUIDE_KEY)) return;
  const g = document.createElement('div');
  g.className = 'guide';
  g.innerHTML = `
    <div class="guide-head">
      <div class="guide-mark">${icon('info', 20)}</div>
      <div>
        <h3>Как устроена консоль</h3>
        <p class="muted">Три шага — и вы в курсе.</p>
      </div>
    </div>
    <div class="guide-steps">
      <div class="guide-step"><div class="guide-num">1</div><p><b>Посты</b> — главное: стажировки, вакансии, мероприятия и опросы.
        Меню «⋯» у каждой строки: редактировать, опубликовать, снять, в архив.</p></div>
      <div class="guide-step"><div class="guide-num">2</div><p><b>Анкеты</b> создаются отдельно и привязываются к посту вместо внешней ссылки —
        студент заполнит её прямо в приложении. Ответы — в «Анкеты → Ответы», можно выгрузить CSV.</p></div>
      <div class="guide-step"><div class="guide-num">3</div><p><b>Статус и даты</b> решают, кто и когда увидит пост: «Опубликован» и дата публикации
        (будущая дата — отложенная публикация) плюс дата окончания (когда она проходит, пост сам уходит в архив). Черновики студентам не видны.</p></div>
    </div>
    <div class="guide-actions"><button class="btn btn-primary" id="guide-ok">Понятно, начать</button></div>`;
  page.prepend(g);
  (g.querySelector('#guide-ok') as HTMLButtonElement).onclick = () => {
    localStorage.setItem(GUIDE_KEY, '1');
    g.remove();
  };
}

// Онбординг-подсказка для раздела: что здесь редактируется и как это
// выглядит в приложении. Показывается один раз.
const SECTION_TOURS: Record<string, { title: string; items: [string, string][] }> = {
  orgs: {
    title: 'Организации',
    items: [
      ['Кто здесь', 'Компании-работодатели и подразделения вуза. Их имена студенты видят как автора поста.'],
      ['Служебные', '«Администрация проекта» — служебная: скрыта в приложении, удалить нельзя.'],
      ['Удаление', 'Посты удаляемой организации не пропадают: они снимаются с публикации и попадают во вкладку «Отозванные».'],
    ],
  },
  banners: {
    title: 'Баннеры',
    items: [
      ['Кто здесь', 'Слайды карусели «Актуальное» на главном экране приложения — крупная картинка с текстом.'],
      ['Порядок', 'Перетаскивайте карточки мышью — порядок в карусели обновится сразу. Клик по карточке — меню: скрыть, редактировать, удалить.'],
      ['Ссылка', 'Ведёт либо на пост (#ID из раздела «Посты») — приложение откроет его карточку, либо на внешний сайт.'],
    ],
  },
  forms: {
    title: 'Анкеты',
    items: [
      ['Кто здесь', 'Опросы и регистрационные формы: студенты заполняют их прямо в приложении, ответы приходят сюда.'],
      ['Привязка', 'Анкета указывается в посте вместо внешней ссылки — кнопка в приложении станет «Заполнить анкету».'],
      ['Клик по названию', 'Открывает карточку анкеты: статистика, графики по вопросам, все ответы и выгрузка CSV.'],
    ],
  },
  catalogs: {
    title: 'Справочники',
    items: [
      ['Кто здесь', 'Списки для входного опроса приложения: институты, уровни обучения, интересы студента.'],
      ['Порядок и видимость', 'Перетаскивайте строки — это порядок в опросе. «Скрыть из опроса» убирает элемент, не ломая заполненные профили.'],
      ['Резерв', 'Если приложение офлайн, в опросе показывается встроенный запас — пустая коллекция не ломает опрос.'],
    ],
  },
};

function renderSectionTour(page: HTMLElement, key: string) {
  const t = SECTION_TOURS[key];
  if (!t || localStorage.getItem(`tour_${key}_v1`)) return;
  localStorage.setItem(`tour_${key}_v1`, '1');
  const d = document.createElement('div');
  d.className = 'guide';
  d.innerHTML = `
    <div class="guide-head">
      <div class="guide-mark">${icon('info', 20)}</div>
      <div><h3>${t.title}</h3><p class="muted">Что здесь и как это выглядит в приложении.</p></div>
    </div>
    <div class="guide-steps">
      ${t.items.map(([h, p], i) => `<div class="guide-step"><div class="guide-num">${i + 1}</div><p><b>${h}.</b> ${p}</p></div>`).join('')}
    </div>
    <div class="guide-actions"><button class="btn btn-primary" id="stour-ok">Понятно</button></div>`;
  page.prepend(d);
  (d.querySelector('#stour-ok') as HTMLButtonElement).onclick = () => d.remove();
}

async function render() {
  const admin = currentAdmin();
  if (!admin) return renderLogin();

  // Стартовая страница после входа — «Главная» (сводка с инструкциями).
  const hash = location.hash || '#/home';
  // Страницы назначают onaiapply; при уходе со страницы обработчик сбрасываем.
  (window as unknown as { onaiapply?: unknown }).onaiapply = undefined;
  const isView = hash.startsWith('#/post?');
  const isForm = hash === '#/post-new' || hash.startsWith('#/post-edit?');
  const isFormPage = hash.startsWith('#/form?');
  const isPostFormQ = hash.startsWith('#/post-form-questions?');
  const isResponses = hash.startsWith('#/form-responses?');
  const isModeration = hash.startsWith('#/moderation');
  const isProfile = hash.startsWith('#/profile');
  const isMembers = hash.startsWith('#/members'); // легаси → #/orgs?tab=members
  const isOrgSection = hash.startsWith('#/orgs');
  // Подсветка в сайдбаре: вложенные страницы относятся к своим разделам
  // (карточка анкеты — к «Анкетам», карточка/редактор поста — к «Постам»).
  const activeHash =
    isFormPage || isResponses || isPostFormQ
      ? '#/forms'
      : isView || isForm
        ? '#/posts'
        : (hash.split('?')[0] ?? hash);
  const isHome = hash === '#/home' || hash === '#/home-editor';
  const baseRoute = ROUTES.find((r) => r.hash === hash) ?? ROUTES.find((r) => r.hash === activeHash) ?? ROUTES[0];
  const route = {
    hash: isHome ? '#/home' : isModeration ? '#/moderation' : isProfile ? '#/profile' : isMembers ? '#/orgs?tab=members' : isOrgSection ? '#/orgs' : baseRoute.hash,
    title: isHome ? 'Главная' : isModeration ? 'Модерация' : isProfile ? 'Мой профиль' : isOrgSection ? (admin.role === 'org_admin' ? 'Организация' : 'Организации') : baseRoute.title,
    ic: baseRoute.ic,
  };
  // Разделы, недоступные сотрудникам организаций: модераторская служба.
  // «Организация» доступна начальнику (свои настройки + сотрудники).
  const staffOnly = ['#/banners', '#/catalogs'];
  const deniedForOrg =
    admin.isOrg &&
    (staffOnly.includes(baseRoute.hash) ||
      isModeration ||
      isPostFormQ ||
      (isMembers && admin.role !== 'org_admin') ||
      (isOrgSection && admin.role !== 'org_admin')) &&
    !isProfile &&
    !isFormPage;
  const canProfile = admin.role !== 'super';
  const navItems =
    admin.isOrg
      ? [
          { hash: '#/posts', title: 'Мои посты', ic: 'calendar' },
          ...(admin.role === 'org_admin' ? [{ hash: '#/orgs?tab=settings', title: 'Организация', ic: 'building' }] : []),
          ...(canProfile ? [{ hash: '#/profile', title: 'Мой профиль', ic: 'info' }] : []),
        ]
      : admin.role === 'moderator'
        ? [
            { hash: '#/moderation', title: 'Модерация', ic: 'eye' },
            { hash: '#/posts', title: 'Все посты', ic: 'calendar' },
            ...(canProfile ? [{ hash: '#/profile', title: 'Мой профиль', ic: 'info' }] : []),
          ]
        : admin.isStaff
          ? [
              { hash: '#/moderation', title: 'Модерация', ic: 'eye' },
              ...ROUTES,
              ...(canProfile ? [{ hash: '#/profile', title: 'Мой профиль', ic: 'info' }] : []),
            ]
          : ROUTES;

  app.innerHTML = `
    <div class="frame">
      <nav class="side">
        <div class="brand">
          <img class="brand-mark" src="/logo.webp" alt="" />
          <div><div class="brand-name">Поиск МИРЭА</div><div class="brand-sub">консоль редактора</div></div>
        </div>
        <div class="navgroup">${admin.isOrg ? 'Моя организация' : 'Контент'}</div>
        ${[{ hash: '#/home', title: 'Главная', ic: 'info' }, ...navItems]
          .map((m) => `<a href="${m.hash}" title="${esc(m.title)}" aria-label="${esc(m.title)}" class="${m.hash === route.hash ? 'active' : ''}">${icon(m.ic, 16)} <span class="nav-label">${m.title}</span></a>`)
          .join('')}
      </nav>
      <div class="main">
        <header class="topbar">
          <div class="topbar-title">${esc(
            isModeration
              ? 'Модерация'
              : isOrgSection
                ? admin.role === 'org_admin'
                  ? 'Организация'
                  : 'Организации'
                : isMembers
                  ? 'Сотрудники'
                  : isProfile
                    ? 'Мой профиль'
                    : isFormPage
                      ? 'Карточка анкеты'
                      : isPostFormQ
                        ? 'Анкета поста (шаг 2)'
                        : isForm
                          ? hash === '#/post-new'
                            ? 'Новый пост'
                            : 'Редактирование поста'
                          : isView
                            ? 'Карточка поста'
                            : route.title,
          )}</div>
          <div id="usercard-host"></div>
        </header>
        <main class="content" id="page"></main>
      </div>
    </div>`;

  renderUserCard(document.getElementById('usercard-host')!, admin, render);

  const page = document.getElementById('page')!;
  const back = () => {
    location.hash = admin.isOrg ? '#/posts' : '#/posts';
  };
  try {
    if (pbMustChange() && !isProfile && admin.role !== 'super') {
      // Первый вход по временному паролю — пока не сменит, никуда не пускаем.
      location.hash = '#/profile';
    } else if (hash === '#/home-editor' && (admin.role === 'super' || admin.role === 'super_admin' || admin.role === 'administrator')) {
      await renderHomeEditor(page);
    } else if (hash === '#/home') {
      await renderHome(page, admin);
    } else if (deniedForOrg) {
      location.hash = '#/posts';
    } else if (isModeration && admin.isStaff) {
      await renderModeration(page);
    } else if (isMembers) {
      // Старые ссылки: «Сотрудники» теперь вкладка раздела «Организации».
      location.hash = '#/orgs?tab=members';
    } else if (isProfile && admin.role !== 'super') {
      await renderProfile(page);
    } else if (isView) {
      const id = new URLSearchParams(hash.split('?')[1] ?? '').get('id');
      await renderPostView(page, id, back);
    } else if (isFormPage) {
      const qs = new URLSearchParams(hash.split('?')[1] ?? '');
      const id = qs.get('id');
      if (id) await renderFormPage(page, id, qs.get('sub') ?? 'info');
    } else if (hash.startsWith('#/form-responses?')) {
      // легаси-ссылки: старая страница ответов → новая страница анкеты
      const id = new URLSearchParams(hash.split('?')[1] ?? '').get('id');
      if (id) await renderFormPage(page, id, 'analytics');
    } else if (isPostFormQ) {
      const id = new URLSearchParams(hash.split('?')[1] ?? '').get('post');
      if (id) await renderPostFormQuestions(page, id);
    } else if (isForm) {
      const id = hash === '#/post-new' ? null : new URLSearchParams(hash.split('?')[1] ?? '').get('id');
      await renderPostForm(page, id ?? null);
    } else if (route.hash === '#/posts') {
      await renderPosts(page);
      renderGuide(page);
    } else if (route.hash === '#/orgs') {
      const q = new URLSearchParams(hash.split('?')[1] ?? '');
      await renderOrgSection(page, q.get('tab') ?? 'settings', q.get('id') ?? undefined);
      renderSectionTour(page, 'orgs');
    } else if (route.hash === '#/forms') {
      await renderForms(page);
      renderSectionTour(page, 'forms');
    } else if (route.hash === '#/catalogs') {
      const tab = new URLSearchParams(hash.split('?')[1] ?? '').get('tab') ?? 'institutes';
      await renderCatalogs(page, tab);
      renderSectionTour(page, 'catalogs');
    } else {
      await renderBanners(page);
      renderSectionTour(page, 'banners');
    }
  } catch (e) {
    page.innerHTML = `<div class="card"><div class="error">${esc((e as Error).message)}</div></div>`;
  }
  mountAiButton(hash);
}

function renderLogin(err = '') {
  app.innerHTML = `
    <div class="login-wrap"><div class="login">
      <img class="login-mark" src="/logo.webp" alt="" />
      <h2>Вход в консоль</h2>
      <p class="muted">Суперпользователь или учётная запись сотрудника организации.</p>
      ${err ? `<div class="error">${esc(err)}</div>` : ''}
      <form id="f">
        <label>Логин<input id="login" type="text" placeholder="email" required autocomplete="username" /></label>
        <label>Пароль<input id="pass" type="password" placeholder="пароль" required autocomplete="current-password" /></label>
        <button class="btn btn-primary" type="submit">Войти</button>
      </form>
    </div></div>`;

  (document.getElementById('f') as HTMLFormElement).onsubmit = async (e) => {
    e.preventDefault();
    const identity = (document.getElementById('login') as HTMLInputElement).value.trim();
    const password = (document.getElementById('pass') as HTMLInputElement).value;
    try {
      await pbLogin(identity, password);
      location.hash = '#/home';
      render();
    } catch (er) {
      renderLogin((er as Error).message);
    }
  };
  (document.getElementById('login') as HTMLInputElement).focus();
}

window.addEventListener('hashchange', render);
render();
