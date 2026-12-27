export function esc(s: unknown): string {
  const str = s == null ? '' : typeof s === 'string' ? s : String(s);
  return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

/** Accept only absolute web URLs from records before putting them in an href or src. */
export function safeWebUrl(value: unknown): string | null {
  if (typeof value !== 'string' || value.length > 2048) return null;
  try {
    const url = new URL(value.trim());
    if (!['https:', 'http:'].includes(url.protocol) || !url.hostname || url.username || url.password) return null;
    return url.href;
  } catch {
    return null;
  }
}

// Скелетон загрузки вместо текста «Загрузка…»: форма повторяет будущие строки.
export function skeletonTable(rows = 6): string {
  return `<div class="skel-table">${Array.from({ length: rows })
    .map(
      () => `<div class="skel-row">
        <div class="skel skel-thumb"></div>
        <div class="skel skel-line" style="flex:3"></div>
        <div class="skel skel-line" style="flex:1"></div>
        <div class="skel skel-line" style="flex:1"></div>
        <div class="skel skel-line" style="flex:1"></div>
      </div>`,
    )
    .join('')}</div>`;
}

// Компонованное пустое состояние вместо голой надписи.
export function emptyState(title: string, hint: string): string {
  return `<div class="card"><div class="empty">
    <svg class="ic" width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 13h5l1.5 2.5h5L16 13h5"/><path d="M3 13l3-8h12l3 8v6a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-6z"/></svg>
    <div class="empty-title">${esc(title)}</div>
    <div class="empty-hint">${esc(hint)}</div>
  </div></div>`;
}

export interface Dated {
  status: string;
  published_at: string | null;
  end_date: string | null;
}

// Производный статус поста: в PocketBase хранятся published|draft|withdrawn
// (+легаси pending_review/rejected), остальное выводится из дат (guide §2.1).
export type PostState = 'draft' | 'scheduled' | 'active' | 'archived' | 'withdrawn';

export function postState(p: Dated, now = Date.now()): PostState {
  if (p.status === 'withdrawn') return 'withdrawn';
  if (p.status !== 'published') return 'draft';
  const pub = p.published_at ? Date.parse(p.published_at) : 0;
  if (pub > now) return 'scheduled';
  if (p.end_date && Date.parse(p.end_date) < now) return 'archived';
  return 'active';
}

export const STATE_LABEL: Record<PostState, string> = {
  draft: 'Черновик',
  scheduled: 'Отложен',
  active: 'Опубликован',
  archived: 'В архиве',
  withdrawn: 'Отозван',
};

export function stateBadge(p: Dated): string {
  const s = postState(p);
  return `<span class="st st-${s}">${STATE_LABEL[s]}</span>`;
}

export function fmtDate(d: string | null | undefined): string {
  if (!d) return '—';
  return d.slice(0, 10).split('-').reverse().join('.');
}

export function fmtDateTime(d: string | null | undefined): string {
  if (!d) return '—';
  const dt = new Date(d);
  const p = (n: number) => String(n).padStart(2, '0');
  return `${fmtDate(d)} ${p(dt.getHours())}:${p(dt.getMinutes())}`;
}

const MONTHS_SHORT = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'];

// Человеческая дата для таблицы: «сегодня», «завтра», «до 15 ноя», «12 окт».
export function fmtDayHuman(d: string | null | undefined, now = new Date()): string {
  if (!d) return '—';
  const dt = new Date(d);
  const one = 86400000;
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const day = new Date(dt.getFullYear(), dt.getMonth(), dt.getDate());
  const diff = Math.round((day.getTime() - today.getTime()) / one);
  const md = `${dt.getDate()} ${MONTHS_SHORT[dt.getMonth()]}`;
  if (diff === 0) return 'сегодня';
  if (diff === 1) return 'завтра';
  if (diff === -1) return 'вчера';
  if (dt.getFullYear() !== now.getFullYear()) return `${md} ${dt.getFullYear() % 100}`;
  return md;
}

// Строка даты для колонки «Даты» таблицы постов:
// главная строка — живое событие (до/идёт/окончено), подпись — дата публикации.
export function datesCell(p: { start_date: string | null; end_date: string | null; published_at: string | null }): string {
  const now = Date.now();
  const end = p.end_date ? Date.parse(p.end_date) : null;
  const start = p.start_date ? Date.parse(p.start_date) : null;
  let main: string;
  let cls = '';
  if (end !== null && end < now) {
    main = `окончился ${fmtDayHuman(p.end_date)}`;
    cls = 'over';
  } else if (start && start > now) {
    main = `начнётся ${fmtDayHuman(p.start_date)}`;
  } else if (end !== null) {
    main = `до ${fmtDayHuman(p.end_date)}`;
    if (end - now < 3 * 86400000) cls = 'now';
  } else if (start) {
    main = fmtDayHuman(p.start_date);
  } else {
    main = 'бессрочно';
  }
  const sub = p.published_at ? `публ. ${fmtDayHuman(p.published_at)}` : '';
  return `<div class="dates ${cls}">${main}</div>${sub ? `<div class="dates sub">${sub}</div>` : ''}`;
}

// ---- Мини-рендер Markdown (без библиотек) ----
// Покрывает рабочее подмножество: # заголовки, **жирный**, *курсив*,
// `код`, ```блоки```, списки (- и 1.), > цитаты, [ссылки](url), --- разделители.
// Голый текст и HTML-описания старых постов тоже корректны: экранируем всё.

export function mdToHtml(src: string): string {
  const esc1 = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  const inline = (s: string) =>
    esc1(s)
      .replace(/`([^`]+)`/g, '<code>$1</code>')
      .replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>')
      .replace(/\*([^*]+)\*/g, '<i>$1</i>')
      .replace(/\[([^\]]+)\]\((https?:\/\/[^)\s"'<>]+)\)/g, (match, label: string, escapedUrl: string) => {
        const href = safeWebUrl(escapedUrl.replace(/&amp;/g, '&'));
        if (!href) return label;
        const attr = href.replace(/&/g, '&amp;').replace(/"/g, '&quot;');
        return `<a href="${attr}" target="_blank" rel="noopener noreferrer">${label}</a>`;
      });

  const lines = src.replace(/\r\n/g, '\n').split('\n');
  const out: string[] = [];
  let list: 'ul' | 'ol' | null = null;
  let inCode = false;
  let quote: string[] | null = null;

  const closeList = () => {
    if (list) {
      out.push(`</${list}>`);
      list = null;
    }
  };
  const closeQuote = () => {
    if (quote) {
      out.push(`<blockquote>${inline(quote.join(' '))}</blockquote>`);
      quote = null;
    }
  };

  for (const raw of lines) {
    const line = raw.trimEnd();
    if (/^```/.test(line.trim())) {
      if (inCode) {
        out.push('</code></pre>');
        inCode = false;
      } else {
        closeList();
        closeQuote();
        out.push('<pre><code>');
        inCode = true;
      }
      continue;
    }
    if (inCode) {
      out.push(esc1(raw) + '\n');
      continue;
    }
    if (!line.trim()) {
      closeList();
      closeQuote();
      continue;
    }
    const h = line.match(/^(#{1,3})\s+(.*)$/);
    if (h) {
      closeList();
      closeQuote();
      out.push(`<h${h[1].length + 2}>${inline(h[2])}</h${h[1].length + 2}>`);
      continue;
    }
    if (/^(---|\*\*\*)\s*$/.test(line)) {
      closeList();
      closeQuote();
      out.push('<hr>');
      continue;
    }
    if (/^>\s?/.test(line)) {
      closeList();
      const q = line.replace(/^>\s?/, '');
      if (!quote) quote = [];
      quote.push(q);
      continue;
    }
    closeQuote();
    const ul = line.match(/^[-*]\s+(.*)$/);
    if (ul) {
      if (list !== 'ul') {
        closeList();
        list = 'ul';
        out.push('<ul>');
      }
      out.push(`<li>${inline(ul[1])}</li>`);
      continue;
    }
    const ol = line.match(/^\d+[.)]\s+(.*)$/);
    if (ol) {
      if (list !== 'ol') {
        closeList();
        list = 'ol';
        out.push('<ol>');
      }
      out.push(`<li>${inline(ol[1])}</li>`);
      continue;
    }
    closeList();
    out.push(`<p>${inline(line)}</p>`);
  }
  closeList();
  closeQuote();
  if (inCode) out.push('</code></pre>');
  return out.join('\n');
}

// Русские склонения для счётчиков консоли.
export const plural = (n: number, one: string, few: string, many: string): string => {
  const m10 = n % 10;
  const m100 = n % 100;
  if (m10 === 1 && m100 !== 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20)) return few;
  return many;
};

// Сжатие картинки перед загрузкой в PocketBase (лимит полей — 2 МБ).
// Работает через canvas, без библиотек: сначала уменьшает стороны до maxSide,
// затем кодирует в WebP (жмёт на ~30% лучше JPEG и сохраняет прозрачность),
// понижая качество, пока файл не влезет в maxBytes. Если браузер не умеет
// WebP — откат на JPEG. PNG от нейросетей часто весят по 5–10 МБ и ломали
// сохранение постов.
export async function compressImage(
  file: File,
  maxBytes = 1_900_000,
  maxSide = 2000,
): Promise<File> {
  if (file.size <= maxBytes) return file;
  const url = URL.createObjectURL(file);
  try {
    const img = await new Promise<HTMLImageElement>((res, rej) => {
      const i = new Image();
      i.onload = () => res(i);
      i.onerror = () => rej(new Error('не удалось прочитать картинку'));
      i.src = url;
    });
    let { width, height } = img;
    const k = Math.min(1, maxSide / Math.max(width, height));
    width = Math.max(1, Math.round(width * k));
    height = Math.max(1, Math.round(height * k));
    const c = document.createElement('canvas');
    c.width = width;
    c.height = height;
    c.getContext('2d')!.drawImage(img, 0, 0, width, height);

    // Какой формат умеет кодировать этот браузер: WebP, иначе JPEG.
    const probe = await new Promise<Blob | null>((res) => c.toBlob(res, 'image/webp', 0.9));
    const mime = probe && probe.type === 'image/webp' ? 'image/webp' : 'image/jpeg';
    const ext = mime === 'image/webp' ? '.webp' : '.jpg';

    // Пробуем качество от высокого к низкому, пока размер не уместится.
    for (let q = 0.9; q >= 0.35; q -= 0.12) {
      const blob = await new Promise<Blob | null>((res) => c.toBlob(res, mime, q));
      if (blob && blob.size <= maxBytes) {
        return new File([blob], file.name.replace(/\.(jpe?g|jfif|png|webp|avif|gif)$/i, '') + ext, { type: mime });
      }
    }
    throw new Error(
      `«${file.name}» весит ${(file.size / 1e6).toFixed(1)} МБ — не удалось сжать до 2 МБ. Возьмите картинку поменьше.`,
    );
  } finally {
    URL.revokeObjectURL(url);
  }
}
