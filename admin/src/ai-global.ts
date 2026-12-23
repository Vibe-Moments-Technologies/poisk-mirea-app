import { icon } from './icons';
import { mountAiPanel } from './ai-panel';
import type { AiTarget } from './ai';

// Глобальная кнопка вызова ИИ-помощника в шапке. Панель не открывается сама —
// пользователь решает, когда её показать; цель (пост/анкета/баннер/орг)
// определяется текущим маршрутом.
export function mountAiButton(hash: string) {
  document.getElementById('ai-trigger')?.remove();
  const bar = document.querySelector('.topbar');
  if (!bar) return;
  // Не показываем кнопку на страницах просмотра/статистики — только в редакторах.
  const editing =
    hash.startsWith('#/post-new') ||
    hash.startsWith('#/post-edit') ||
    (hash.startsWith('#/form?') && !!document.getElementById('f-save')) ||
    hash.startsWith('#/post-form-questions') ||
    hash.startsWith('#/banners') ||
    hash.startsWith('#/orgs');
  if (!editing) { document.getElementById('ai-trigger')?.remove(); return; }
  let target: AiTarget | null = null;
  if (hash.startsWith('#/post-new')) target = { kind: 'post', hint: 'создание нового поста' };
  else if (hash.startsWith('#/post-edit')) target = { kind: 'post', hint: 'редактирование существующего поста — сохрани структуру' };
  else if (hash.startsWith('#/form?')) target = { kind: 'form', hint: 'редактирование существующей анкеты' };
  else if (hash.startsWith('#/post-form-questions')) target = { kind: 'form', hint: 'создание анкеты для поста' };
  else if (hash.startsWith('#/banners') || hash.startsWith('#/banner')) target = { kind: 'banner', hint: 'баннер главной' };
  else if (hash.startsWith('#/orgs')) target = { kind: 'org', hint: 'настройки организации' };
  if (!target) return;
  const btn = document.createElement('button');
  btn.id = 'ai-trigger';
  btn.className = 'btn auto';
  btn.title = 'ИИ-помощник: заполнить поля по запросу';
  btn.innerHTML = `${icon('sparkle', 16)} ИИ`;
  btn.onclick = () => {
    mountAiPanel(document.body, target!, (p) => {
      window.dispatchEvent(new CustomEvent('ai:apply', { detail: p }));
    });
  };
  // Ставим кнопку ВНУТРЬ заголовка (<h2>) — в одну строку, не под ним.
  const heading = document.querySelector('#page h2');
  if (heading) {
    heading.appendChild(btn);
    btn.classList.add('ai-inline');
  } else {
    bar.insertBefore(btn, bar.querySelector('#usercard-host'));
  }
}
