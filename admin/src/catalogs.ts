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

export const INSTITUTES = [
  { id: 'ikb', short: 'ИКБ' },
  { id: 'iii', short: 'ИИИ' },
  { id: 'iit', short: 'ИИТ' },
  { id: 'itu', short: 'ИТУ' },
  { id: 'iptip', short: 'ИПТИП' },
  { id: 'itht', short: 'ИТХТ' },
  { id: 'iri', short: 'ИРИ' },
  { id: 'kpk', short: 'КПК' },
  { id: 'pish', short: 'ПИШ' },
  { id: 'fryazino', short: 'Фрязино' },
];

export const DIRECTIONS = [
  { id: 'applicant', title: 'Абитуриент' },
  { id: 'bachelor', title: 'Бакалавриат' },
  { id: 'specialist', title: 'Специалитет' },
  { id: 'master', title: 'Магистратура' },
  { id: 'postgrad', title: 'Аспирантура' },
  { id: 'graduate', title: 'Выпускник' },
  { id: 'teacher', title: 'Преподаватель' },
  { id: 'any', title: 'Не важно' },
];
