// Инлайновые SVG-иконки в стиле Phosphor (stroke 1.8, viewBox 24).
// Без библиотек и спрайтов: единственный источник иконок консоли.
// Заменяют эмодзи (👁 ✎ 🗑 ⭐ …) — те рендерятся системным шрифтом и выглядят
// по-разному на каждой платформе.

const PATHS: Record<string, string> = {
  eye: '<path d="M2.5 12s3.5-6.5 9.5-6.5S21.5 12 21.5 12s-3.5 6.5-9.5 6.5S2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
  pencil: '<path d="M4 20h4L20 8a2.83 2.83 0 0 0-4-4L4 16v4z"/><path d="M13.5 6.5l4 4"/>',
  trash: '<path d="M4 7h16"/><path d="M10 4h4"/><path d="M6 7l1 13h10l1-13"/><path d="M10 11v5"/><path d="M14 11v5"/>',
  send: '<path d="M21 3L3 10.5l6.5 3L13 21l8-18z"/><path d="M9.5 13.5L21 3"/>',
  unpublish: '<path d="M12 4v11"/><path d="M8 11l4 4 4-4"/><path d="M5 20h14"/>',
  archive: '<rect x="3" y="4" width="18" height="5" rx="1"/><path d="M5 9v9a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V9"/><path d="M10 13h4"/>',
  restore: '<path d="M4 5v5h5"/><path d="M4.6 10a8 8 0 1 1-.6 4"/>',
  plus: '<path d="M12 5v14"/><path d="M5 12h14"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="M16.5 16.5L21 21"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5"/><path d="M12 7.8v.4"/>',
  x: '<path d="M6 6l12 12"/><path d="M18 6L6 18"/>',
  check: '<path d="M4.5 12.5l5 5L19.5 7"/>',
  logout: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 8l4 4-4 4"/><path d="M20 12H9"/>',
  warning: '<path d="M12 3.5L2.5 20h19L12 3.5z"/><path d="M12 10v4"/><path d="M12 17v.4"/>',
  inbox: '<path d="M3 13h5l1.5 2.5h5L16 13h5"/><path d="M3 13l3-8h12l3 8v6a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-6z"/>',
  star: '<path d="M12 3l2.7 5.6 6.1.8-4.4 4.3 1 6-5.4-2.9-5.4 2.9 1-6L3.2 9.4l6.1-.8L12 3z"/>',
  calendar: '<rect x="3.5" y="5" width="17" height="16" rx="2"/><path d="M3.5 10h17"/><path d="M8 3v4"/><path d="M16 3v4"/>',
  building: '<rect x="5" y="3.5" width="14" height="17" rx="1"/><path d="M9 8h2"/><path d="M13 8h2"/><path d="M9 12h2"/><path d="M13 12h2"/><path d="M10.5 20.5v-4h3v4"/>',
  flag: '<path d="M5 21V4"/><path d="M5 5h13l-2.5 4L18 13H5"/>',
  external: '<path d="M9 5H5a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-4"/><path d="M14 3h7v7"/><path d="M21 3l-9 9"/>',
  dots: '<path d="M5 12h.01"/><path d="M12 12h.01"/><path d="M19 12h.01"/>',
  clipboard: '<rect x="8" y="2" width="8" height="4" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="M9 12h6"/><path d="M9 16h4"/>',
  download: '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="M7 10l5 5 5-5"/><path d="M12 15V3"/>',
  up: '<path d="M12 19V5"/><path d="M5 12l7-7 7 7"/>',
  down: '<path d="M12 5v14"/><path d="M19 12l-7 7-7-7"/>',
  right: '<path d="M9 5l7 7-7 7"/>',
  left: '<path d="M15 5l-7 7 7 7"/>',
  chart: '<path d="M3 3v18h18"/><path d="M7 14v4"/><path d="M12 9v9"/><path d="M17 5v13"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2"/><path d="M12 19.5v2"/><path d="M2.5 12h2"/><path d="M19.5 12h2"/><path d="M5 5l1.4 1.4"/><path d="M17.6 17.6L19 19"/><path d="M19 5l-1.4 1.4"/><path d="M6.4 17.6L5 19"/>',
  moon: '<path d="M20 13.5A8 8 0 0 1 10.5 4 8 8 0 1 0 20 13.5z"/>',
  themeauto: '<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5a8.5 8.5 0 0 0 0 17V3.5z" fill="currentColor" stroke="none"/>',
  sunmoon: '<path d="M8 4.5a7.5 7.5 0 1 0 0 15 7.5 7.5 0 0 1 0-15z"/><path d="M14 6.5v2"/><path d="M14 15.5v2"/><path d="M18.5 12h-2"/><path d="M16.5 8l-1.2 1.2"/><path d="M16.5 16l-1.2-1.2"/>',
  sparkle: '<path d="M12 2l1.8 5.2L19 9l-5.2 1.8L12 16l-1.8-5.2L5 9l5.2-1.8L12 2z"/><path d="M18.5 15l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8.8-2.2z"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M12 2.5v2"/><path d="M12 19.5v2"/><path d="M2.5 12h2"/><path d="M19.5 12h2"/><path d="M5 5l1.4 1.4"/><path d="M17.6 17.6L19 19"/><path d="M19 5l-1.4 1.4"/><path d="M6.4 17.6L5 19"/>',
};

export type IconName = keyof typeof PATHS | string;

export function icon(name: IconName, size = 20): string {
  const paths = PATHS[name] ?? PATHS.info;
  return `<svg class="ic" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths}</svg>`;
}
