import { signOut, roleLabel, type Admin } from './auth';
import { esc } from './ui';
import { icon } from './icons';
import { confirmDialog } from './dialog';
import { applyTheme, themeMode, type ThemeMode } from './main';

// Карточка администратора вверху справа: меню по наведению и по клику.
export function renderUserCard(host: HTMLElement, admin: Admin, rerender: () => void) {
  const initial = (admin.email || '?').charAt(0).toUpperCase();
  const mode = themeMode();
  host.innerHTML = `
    <div class="usercard" id="ucard" tabindex="0">
      <div class="avatar">${esc(initial)}</div>
      <div class="ucard-text">
        <div class="ucard-name">${esc(admin.email)}</div>
        <div class="ucard-role">${esc(roleLabel(admin.role))}</div>
      </div>
      <div class="ucard-menu" id="umenu">
        <div class="utheme">
          <span class="utheme-label">${icon('sunmoon', 16)} Тема</span>
          <div class="utheme-seg" role="radiogroup" aria-label="Тема оформления">
            <button class="useg${mode === 'auto' ? ' on' : ''}" data-theme-set="auto" title="Как в системе">${icon('themeauto', 16)}</button>
            <button class="useg${mode === 'light' ? ' on' : ''}" data-theme-set="light" title="Светлая">${icon('sun', 16)}</button>
            <button class="useg${mode === 'dark' ? ' on' : ''}" data-theme-set="dark" title="Тёмная">${icon('moon', 16)}</button>
          </div>
        </div>
        <div class="udiv"></div>
        <button class="umi" id="uinfo">${icon('info', 18)} О консоли</button>
        <div class="udiv"></div>
        <button class="umi danger" id="uout">${icon('logout', 18)} Выйти</button>
      </div>
    </div>`;

  const card = document.getElementById('ucard')!;
  card.onclick = (e) => {
    const t = e.target as HTMLElement;
    if (t.closest('.ucard-menu') && !t.closest('#uinfo')) return;
    card.classList.toggle('open');
  };
  document.addEventListener('click', (e) => {
    if (!(e.target as HTMLElement).closest('#ucard')) card.classList.remove('open');
  });
  host.querySelectorAll<HTMLButtonElement>('[data-theme-set]').forEach((b) => {
    b.onclick = (e) => {
      e.stopPropagation();
      const m = b.dataset.themeSet as ThemeMode;
      localStorage.setItem('theme_mode', m);
      applyTheme(m);
      host.querySelectorAll('[data-theme-set]').forEach((x) => x.classList.toggle('on', x === b));
    };
  });

  document.getElementById('uout')!.onclick = async () => {
    const ok = await confirmDialog({
      title: 'Выйти из консоли?',
      message: 'Вы выйдете из консоли: сохранённый вход будет удалён из браузера, и потребуется войти заново.',
      confirmText: 'Выйти',
      danger: true,
    });
    if (!ok) return;
    signOut();
    location.hash = '';
    rerender();
  };
  document.getElementById('uinfo')!.onclick = () => showInfo();
}

function showInfo() {
  const old = document.getElementById('infobox');
  if (old) {
    old.remove();
    return;
  }
  const box = document.createElement('div');
  box.id = 'infobox';
  box.className = 'infobox';
  box.innerHTML = `
    <h3>О консоли</h3>
    <p>Рабочее место редактора «Поиск МИРЭА»: посты, организации и баннеры
       главной. Данные живёт в PocketBase, изменения видны в мобильном приложении
       сразу.</p>
    <p class="muted">Пост попадает в приложение, когда статус «Опубликован»,
       дата публикации наступила и дата окончания не прошла. Просроченные посты
       уходят в архив сами — верните их, поменяв дату окончания.</p>
    <button class="btn" id="infoclose">Закрыть</button>`;
  document.body.appendChild(box);
  document.getElementById('infoclose')!.onclick = () => box.remove();
}
