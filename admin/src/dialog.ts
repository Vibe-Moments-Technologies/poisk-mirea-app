import { icon } from './icons';

// Замена системных alert/confirm: они — самые «дефолтные» элементы консоли
// и рендерятся по-разному на каждой платформе.

export interface ConfirmOptions {
  title: string;
  message: string;
  confirmText?: string;
  cancelText?: string;
  danger?: boolean;
}

export function confirmDialog(opts: ConfirmOptions): Promise<boolean> {
  return new Promise((resolve) => {
    const done = (result: boolean) => {
      document.removeEventListener('keydown', onKey);
      overlay.remove();
      resolve(result);
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') done(false);
    };
    document.addEventListener('keydown', onKey);

    const overlay = document.createElement('div');
    overlay.className = 'dlg-overlay';
    overlay.innerHTML = `
      <div class="dlg" role="alertdialog" aria-label="${opts.title}">
        <h3 class="dlg-title"></h3>
        <p class="dlg-msg"></p>
        <div class="dlg-actions">
          <button class="btn" data-r="no"></button>
          <button class="btn ${opts.danger ? 'btn-danger' : 'btn-primary'}" data-r="yes"></button>
        </div>
      </div>`;
    (overlay.querySelector('.dlg-title') as HTMLElement).textContent = opts.title;
    (overlay.querySelector('.dlg-msg') as HTMLElement).textContent = opts.message;
    const yes = overlay.querySelector('[data-r="yes"]') as HTMLButtonElement;
    const no = overlay.querySelector('[data-r="no"]') as HTMLButtonElement;
    yes.textContent = opts.confirmText ?? 'Продолжить';
    no.textContent = opts.cancelText ?? 'Отмена';
    yes.onclick = () => done(true);
    no.onclick = () => done(false);
    overlay.onclick = (e) => {
      if (e.target === overlay) done(false);
    };
    document.body.appendChild(overlay);
    yes.focus();
  });
}

export type ToastKind = 'ok' | 'error';

// ---------- Контекстное меню строки (кебаб) ----------
export interface MenuItem {
  label: string;
  icon?: string; // имя иконки из icons.ts
  danger?: boolean;
  action: () => void | Promise<void>;
}

export function openMenu(anchor: HTMLElement, items: MenuItem[]): void {
  closeMenu();
  const menu = document.createElement('div');
  menu.className = 'menu';
  menu.setAttribute('role', 'menu');
  for (const it of items) {
    const b = document.createElement('button');
    b.className = `umi${it.danger ? ' danger' : ''}`;
    b.setAttribute('role', 'menuitem');
    b.innerHTML = `${icon(it.icon ?? 'check', 18)}<span></span>`;
    (b.querySelector('span') as HTMLElement).textContent = it.label;
    b.onclick = () => {
      closeMenu();
      void it.action();
    };
    menu.appendChild(b);
  }
  document.body.appendChild(menu);
  const r = anchor.getBoundingClientRect();
  const mw = menu.offsetWidth;
  const mh = menu.offsetHeight;
  menu.style.left = `${Math.min(r.right - mw, window.innerWidth - mw - 8)}px`;
  menu.style.top = `${r.bottom + 4 + mh > window.innerHeight ? Math.max(8, r.top - mh - 4) : r.bottom + 4}px`;

  currentMenu = menu;
  setTimeout(() => {
    document.addEventListener('click', onDocClick, { once: true });
    document.addEventListener('keydown', onEsc, { once: true });
  }, 0);
}

let currentMenu: HTMLElement | null = null;
function onDocClick(e: MouseEvent) {
  if (currentMenu && !currentMenu.contains(e.target as Node)) closeMenu();
  else if (currentMenu) document.addEventListener('click', onDocClick, { once: true });
}
function onEsc(e: KeyboardEvent) {
  if (e.key === 'Escape') closeMenu();
  else if (currentMenu) document.addEventListener('keydown', onEsc, { once: true });
}
export function closeMenu(): void {
  if (currentMenu) {
    currentMenu.remove();
    currentMenu = null;
  }
}

export function toast(message: string, kind: ToastKind = 'ok'): void {
  const host = document.querySelector('.toast-host') ?? (() => {
    const d = document.createElement('div');
    d.className = 'toast-host';
    document.body.appendChild(d);
    return d;
  })();

  const t = document.createElement('div');
  t.className = `toast toast-${kind}`;
  t.innerHTML = `${icon(kind === 'error' ? 'warning' : 'check', 18)}<span></span>`;
  (t.querySelector('span') as HTMLElement).textContent = message;
  host.appendChild(t);
  const close = () => {
    t.classList.add('out');
    setTimeout(() => t.remove(), 300);
  };
  t.onclick = close;
  setTimeout(close, 4200);
}
