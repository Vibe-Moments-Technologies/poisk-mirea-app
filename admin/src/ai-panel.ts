import { currentAdmin } from './auth';
import { esc } from './ui';
import { icon } from './icons';
import { toast } from './dialog';
import {
  effectiveAiConfig, generateWithAi, hasAiConfig, loadOrgAi, persistMyAi,
  saveMyAiConfig, type AiTarget,
} from './ai';
import type { AiConfig, Org } from './types';
import { pb } from './pb';

// Правая панель ИИ-помощника. Ничего не отправляет в БД — только заполняет поля
// формы через onApply: вызывающая страница сама решает, что делать с JSON.
export interface ApplyPayload {
  kind: AiTarget['kind'];
  data: Record<string, unknown>;
}

export function mountAiPanel(host: HTMLElement, target: AiTarget, onApply: (p: ApplyPayload) => void) {
  const me = currentAdmin();
  if (!me) return;
  document.querySelectorAll('.ai-panel').forEach((p) => p.remove()); // один экземпляр
  const isStaff = me.role === 'super' || me.role === 'super_admin' || me.role === 'administrator';
  let orgLocked = false;
  let orgCfg: AiConfig | null = null;
  const myCfg = effectiveAiConfig();
  let cfg: AiConfig | null = myCfg;

  const panel = document.createElement('aside');
  panel.className = 'ai-panel';
  panel.innerHTML = `
    <div class="ai-head">
      <div class="ai-title">${icon('sparkle', 18)} ИИ-помощник</div>
      <button class="iconbtn" id="ai-close" title="Скрыть">${icon('x', 16)}</button>
    </div>
    <div class="ai-body">
      <div id="ai-setup"></div>
      <div class="ai-chat" id="ai-chat">
        <div class="ai-hint">Опишите, что нужно создать: тему, организацию, тон, длину. Можно прикрепить текст или файл — ИИ заполнит поля, но <b>ничего не отправит</b>.</div>
      </div>
      <div id="ai-files" class="ai-files"></div>
      <textarea id="ai-prompt" rows="3" placeholder="Например: тестовая вакансия для Центра карьеры, формат гибрид, акцент на аналитику…&#10;Сюда же можно перетащить txt/md/json-файлы."></textarea>
      <div class="row" style="margin-top:8px">
        <button class="iconbtn ai-attach" id="ai-attach" title="Прикрепить файл (txt/md/json/csv)">${icon('plus', 18)}</button>
        <input type="file" id="ai-file" accept=".txt,.md,.json,.csv" multiple hidden />
        <button class="btn btn-primary auto" id="ai-go" style="margin-left:auto">${icon('sparkle', 14)} Сгенерировать</button>
      </div>
      <div id="ai-status" class="hint"></div>
    </div>`;
  host.appendChild(panel);
  panel.querySelector('#ai-close')!.addEventListener('click', () => panel.remove());

  const setup = panel.querySelector('#ai-setup') as HTMLElement;
  const status = panel.querySelector('#ai-status') as HTMLElement;
  const chat = panel.querySelector('#ai-chat') as HTMLElement;
  let attached: { name: string; text: string }[] = [];

  const paintSetup = () => {
    const configured = hasAiConfig(cfg);
    setup.innerHTML = `
      <div class="ai-setup-card">
        <div class="row-between">
          <span class="hint">${configured ? `Модель: ${esc(cfg!.model ?? '')}` : 'API не настроен'}</span>
          <button class="btn auto" id="ai-cfg-toggle">${icon('settings', 14)} ${configured ? 'Изменить' : 'Настроить'}</button>
        </div>
        <div id="ai-cfg-form" style="display:none">
          <label>Base URL<input id="ai-url" value="${esc(cfg?.baseUrl ?? '')}" placeholder="https://api.openai.com/v1" /></label>
          <label>API key<input id="ai-key" type="password" value="${esc(cfg?.apiKey ?? '')}" placeholder="sk-…" /></label>
          <label>Модель<input id="ai-model" value="${esc(cfg?.model ?? '')}" placeholder="gpt-4o-mini" /></label>
          ${orgLocked ? '<span class="hint">Организация задала общий ключ — личные настройки заблокированы.</span>' : ''}
          ${!isStaff ? `<label class="row-inline"><input type="checkbox" id="ai-save" /> Сохранить как личный ключ</label>` : ''}
          <button class="btn auto" id="ai-save-btn">Сохранить</button>
        </div>
      </div>`;
    setup.querySelector('#ai-cfg-toggle')!.addEventListener('click', () => {
      const f = setup.querySelector('#ai-cfg-form') as HTMLElement;
      f.style.display = f.style.display === 'none' ? '' : 'none';
    });
    const saveBtn = setup.querySelector('#ai-save-btn');
    if (saveBtn)
      saveBtn.addEventListener('click', async () => {
        const next: AiConfig = {
          baseUrl: (setup.querySelector('#ai-url') as HTMLInputElement).value.trim(),
          apiKey: (setup.querySelector('#ai-key') as HTMLInputElement).value.trim(),
          model: (setup.querySelector('#ai-model') as HTMLInputElement).value.trim(),
        };
        if (!hasAiConfig(next)) {
          toast('Заполните Base URL, ключ и модель', 'error');
          return;
        }
        const savePersonal = (setup.querySelector('#ai-save') as HTMLInputElement | null)?.checked;
        cfg = next;
        saveMyAiConfig(next);
        if (savePersonal) {
          try {
            await persistMyAi(next);
          } catch (e) {
            toast((e as Error).message, 'error');
          }
        }
        paintSetup();
        toast('AI-настройки сохранены');
      });
  };

  // Если у организации общий ключ — он приоритетнее личного.
  loadOrgAi().then((res) => {
    if (res?.locked && res.cfg) {
      orgLocked = true;
      orgCfg = res.cfg;
      cfg = res.cfg;
      paintSetup();
      return;
    }
    if (res?.cfg && !cfg) {
      orgCfg = res.cfg;
      cfg = res.cfg;
    }
    paintSetup();
  });
  paintSetup();

  const addFiles = async (files: FileList | File[]) => {
    for (const f of files ?? []) {
      const text = await f.text();
      attached.push({ name: f.name, text });
      const chip = document.createElement('div');
      chip.className = 'chip';
      chip.textContent = `${f.name} · ${text.length} зн. ×`;
      chip.title = 'Нажмите, чтобы убрать';
      chip.onclick = () => {
        attached = attached.filter((a) => a.name !== f.name);
        chip.remove();
      };
      panel.querySelector('#ai-files')!.appendChild(chip);
    }
  };
  const fileInput = panel.querySelector('#ai-file') as HTMLInputElement;
  panel.querySelector('#ai-attach')!.addEventListener('click', () => fileInput.click());
  fileInput.addEventListener('change', async (ev) => {
    await addFiles((ev.target as HTMLInputElement).files ?? []);
    fileInput.value = '';
  });
  // Перетаскивание файлов прямо в поле запроса.
  const promptEl = panel.querySelector('#ai-prompt') as HTMLTextAreaElement;
  promptEl.addEventListener('dragover', (e) => { e.preventDefault(); promptEl.classList.add('drop-on'); });
  promptEl.addEventListener('dragleave', () => promptEl.classList.remove('drop-on'));
  promptEl.addEventListener('drop', (e) => {
    e.preventDefault();
    promptEl.classList.remove('drop-on');
    void addFiles(e.dataTransfer?.files ?? []);
  });

  panel.querySelector('#ai-go')!.addEventListener('click', async () => {
    if (!hasAiConfig(cfg)) {
      toast('Сначала настройте AI API в панели', 'error');
      return;
    }
    const prompt = (panel.querySelector('#ai-prompt') as HTMLTextAreaElement).value.trim();
    if (!prompt) {
      toast('Опишите, что нужно сгенерировать', 'error');
      return;
    }
    const btn = panel.querySelector('#ai-go') as HTMLButtonElement;
    btn.disabled = true;
    status.textContent = 'Генерирую…';
    try {
      const data = await generateWithAi(cfg!, target, prompt, attached);
      const bubble = document.createElement('div');
      bubble.className = 'ai-bubble';
      bubble.innerHTML = `<b>${esc(target.kind === 'post' ? 'Пост' : target.kind === 'form' ? 'Анкета' : target.kind === 'banner' ? 'Баннер' : 'Организация')}</b>
        <pre>${esc(JSON.stringify(data, null, 2).slice(0, 3000))}</pre>
        <button class="btn btn-primary auto">${icon('check', 14)} Применить к полям</button>`;
      bubble.querySelector('button')!.addEventListener('click', () => {
        onApply({ kind: target.kind, data });
        toast('Данные подставлены в поля — проверьте и сохраните вручную');
      });
      chat.appendChild(bubble);
      chat.scrollTop = chat.scrollHeight;
      status.textContent = '';
    } catch (e) {
      status.textContent = (e as Error).message;
      toast((e as Error).message, 'error');
    } finally {
      btn.disabled = false;
    }
  });
}

/** Загрузка organization ai-конфига в кэш (вызывать на страницах орг). */
export async function primeOrgAi(org: Org) {
  if (org.ai_config) {
    saveMyAiConfig(org.ai_config);
  }
}
