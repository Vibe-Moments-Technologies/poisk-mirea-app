// Справочники консоли. Значения id совпадают с app/lib/data/catalogs.dart,
// чтобы мобильное приложение понимало те же строки в json-массивах PocketBase.
export const POST_TYPES: Record<string, string> = {
  internship: 'Стажировка',
  vacancy: 'Вакансия',
  event: 'Мероприятие',
  survey: 'Опрос',
};

// Легаси-типы старых записей (см. app/lib/data/catalogs.dart):
// новых записей с ними не создаём, но показываем нейтрально.
export const LEGACY_POST_TYPES: Record<string, string> = {
  scholarship: 'Стипендия',
  project: 'Проект',
};

export const FORMATS: Record<string, string> = {
  online: 'Онлайн',
  offline: 'Офлайн',
  hybrid: 'Гибрид',
};

export const ORG_TYPES: Record<string, string> = {
  university_dept: 'Подразделение вуза',
  partner: 'Партнёр',
  hidden: 'Скрытая (служебная)',
  system: 'Системная (служебная)',
};

export const CAMPUSES = [
  { id: 'vernadsky78', title: 'Вернадского, 78' },
  { id: 'vernadsky86', title: 'Вернадского, 86' },
  { id: 'stromynka', title: 'Стромынка' },
];

import { pbList } from './pb';

export async function educationOptions(collection:'institutes'|'levels', selected:string[] = []) {
  const {items} = await pbList<{code:string; short?:string; title:string; is_active:boolean}>(collection);
  const options = items.filter(i=>i.is_active).map(i=>({id:i.code.toLowerCase(), title:i.short || i.title}));
  for (const id of selected ?? []) {
    if (!options.some(i=>i.id===id)) options.push({id,title:id+' (архив)'});
  }
  return options;
}
