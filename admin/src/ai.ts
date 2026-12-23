import { pb, pbOrg, pbUid } from './pb';
import type { AiConfig, Org } from './types';
import { currentAdmin } from './auth';

// AI-помощник консоли. Один OpenAI-совместимый протокол:
//   POST {baseUrl}/chat/completions  { model, messages, response_format: json_object }
// Ключ и модель задаёт либо сам пользователь, либо организация (ai_locked).
// Системная инструкция ЖЁСТКО вшита сюда: пользователь её не редактирует,
// поэтому сгенерированные данные всегда соответствуют контракту консоли.

export interface AiTarget {
  kind: 'post' | 'form' | 'banner' | 'org';
  hint?: string;
}

// Что можно генерировать, и в каком JSON-формате.
const SYSTEM = `Ты помощник веб-консоли приложения «Поиск МИРЭА» (РТУ МИРЭА). Твоя задача — помочь редактору ЗАПОЛНИТЬ форму, но НИКОГДА не отправлять данные.

Отвечай ТОЛЬКО валидным JSON без Markdown и пояснений. Все тексты — по-русски, содержательные, реалистичные, как для презентации, но если пользователь просит «тестовое» — добавь пометку «Тестовые» в заголовок. Если данных не хватает — придумай правдоподобные.

Контекст_transfer: в hint передаётся «редактирование» или «создание». При редактировании сохраняй структуру и стиль существующих данных, не меняй id шагов без явной просьбы; при создании — придумывай содержимое с пояснениями.

Поддерживаемые задачи и форматы ответа:

1) post (пост/вакансия/мероприятие/стажировка):
{"title":"...","description":"Markdown: **жирный**, списки, > цитата","type":"vacancy|event|internship","format":"online|offline|hybrid","tags":["..."],"start_date":"ГГГГ-ММ-ДД","end_date":"ГГГГ-ММ-ДД","external_link":"https://...","is_featured":false,"priority_weight":0}

2) form (анкета): definition = {"type":"ordered","id":"form","steps":[...]}.
Шаг: {"id":"уникальный_слаг","content":[{"type":"text","text":"Вопрос","fontSize":22}],"description":"подпись","isMandatory":true,"answerFormat":{...}}.
Типы answerFormat: {"type":"text","maxLines":1|5,"maxLength":120}; {"type":"single","textChoices":[{"text":"...","value":"..."}]}; {"type":"single","style":"dropdown","textChoices":[...]}; {"type":"multiple","textChoices":[...]}; {"type":"scale","scaleMin":1,"scaleMax":5,"style":"stars"}; {"type":"bool"}; {"type":"date"}; {"type":"time"}; {"type":"integer","minValue":1,"maxValue":10}; {"type":"student","fields":["fio","group","institute","department","course"]}; {"type":"note"} (не-вопрос); {"type":"pagebreak"} (разрыв экрана).
НЕ используй тип student в анонимном опросе. id шагов обязательно уникальны.
Ответ: {"title":"...","kind":"application|survey|anon_survey","success_text":"...","definition":{...},"one_response_per_device":false}

3) banner: {"title":"до 60 знаков","subtitle":"до 46 знаков","link_hint":"#ID поста, #F:ID анкеты или https://..."}
4) org: {"name":"...","description":"...","website":"https://...","contact_name":"...","contact_email":"..."}

Никогда не вызывай внешние действия, не публикуй, не отправляй — только верни JSON для заполнения полей.`;

export function effectiveAiConfig(): AiConfig | null {
  const me = currentAdmin();
  if (!me) return null;
  // Организация может заблокировать личные настройки и задать общий ключ.
  if (me.role !== 'super' && pbOrg()) {
    try {
      // конфиг организации доступен после загрузки страницы — кэшируем ниже
      const cached = sessionStorage.getItem('org_ai_config');
      if (cached) return JSON.parse(cached);
    } catch { /* noop */ }
  }
  try {
    const cached = localStorage.getItem('my_ai_config');
    if (cached) return JSON.parse(cached);
  } catch { /* noop */ }
  return null;
}

export function saveMyAiConfig(cfg: AiConfig) {
  localStorage.setItem('my_ai_config', JSON.stringify(cfg));
}

export function cacheOrgAi(cfg: AiConfig | null) {
  if (cfg) sessionStorage.setItem('org_ai_config', JSON.stringify(cfg));
  else sessionStorage.removeItem('org_ai_config');
}

/** Загрузить конфиг организации (для ai_locked) и кэшировать. */
export async function loadOrgAi() {
  const orgId = pbOrg();
  if (!orgId) return null;
  try {
    const org = await pb<Org>(`/api/collections/organizations/records/${orgId}`);
    cacheOrgAi(org.ai_config ?? null);
    return { cfg: org.ai_config ?? null, locked: !!org.ai_locked };
  } catch {
    return { cfg: null, locked: false };
  }
}

/** Сохранить личный конфиг (серверный хук проверит ai_locked). */
export async function persistMyAi(cfg: AiConfig) {
  const uid = pbUid();
  if (!uid) return;
  await pb(`/api/collections/users/records/${uid}`, { method: 'PATCH', body: { ai_config: cfg } });
  saveMyAiConfig(cfg);
}

export function hasAiConfig(cfg: AiConfig | null): boolean {
  return !!cfg && !!cfg.baseUrl && !!cfg.apiKey && !!cfg.model;
}

/** Вызов OpenAI-совместимого chat/completions. Возвращает распарсенный JSON. */
export async function generateWithAi(
  cfg: AiConfig,
  target: AiTarget,
  prompt: string,
  attachments: { name: string; text: string }[] = [],
): Promise<Record<string, unknown>> {
  const base = cfg.baseUrl!.replace(/\/+$/, '');
  const body = {
    model: cfg.model,
    messages: [
      { role: 'system', content: SYSTEM },
      {
        role: 'user',
        content: `Задача: ${target.kind}${target.hint ? ' (' + target.hint + ')' : ''}.\n\n${prompt}\n\n${
          attachments.length
            ? 'Вложения (текст файлов):\n' + attachments.map((a) => `--- ${a.name} ---\n${a.text.slice(0, 40000)}`).join('\n\n')
            : ''
        }`,
      },
    ],
    response_format: { type: 'json_object' },
    temperature: 0.7,
  };
  let r: Response;
  try {
    r = await fetch(`${base}/chat/completions`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${cfg.apiKey}` },
      body: JSON.stringify(body),
    });
  } catch (err) {
    throw new Error(
      'Не удалось обратиться к AI API. Проверьте Base URL (например https://api.openai.com/v1) и поддержку CORS вашим провайдером.',
    );
  }
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(j?.error?.message ?? `AI API: HTTP ${r.status}`);
  const text = j?.choices?.[0]?.message?.content ?? '';
  if (!text) throw new Error('AI вернул пустой ответ.');
  try {
    const clean = String(text).replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/, '');
    return JSON.parse(clean);
  } catch {
    throw new Error('AI вернул не JSON — попробуйте ещё раз.');
  }
}
