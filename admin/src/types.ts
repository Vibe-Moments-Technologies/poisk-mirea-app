// Типы записей PocketBase (см. .agent-docs/database-guide.md §2).
export interface Org {
  id: string;
  name: string;
  type: string;
  description: string;
  logo_url: string;
  website: string;
  contact_email: string;
  contact_phone: string;
  contact_name: string;
  /** OpenAI-совместимый конфиг организации (если ai_locked — общий для всех) */
  ai_config?: AiConfig | null;
  /** Запретить сотрудникам менять свои AI-настройки */
  ai_locked?: boolean;
}

/** OpenAI-совместимый конфиг: baseUrl / apiKey / model */
export interface AiConfig {
  baseUrl?: string;
  apiKey?: string;
  model?: string;
}

export interface Post {
  id: string;
  title: string;
  description: string;
  type: string;
  format: string;
  external_link: string;
  image: string;
  start_date: string;
  end_date: string;
  campuses: string[] | null;
  institutes: string[] | null;
  directions: string[] | null;
  tags: string[] | null;
  is_featured: boolean;
  priority_weight: number;
  audience?: Record<string, string[]>;
  status: string;
  views_count: number;
  favorites_count: number;
  published_at: string;
  organization: string;
  form: string;
  issue_qr?: boolean;
  post_id: string;
  author_name: string;
  gallery: string[] | null;
  /** Автор-пользователь (сотрудник организации) */
  author: string;
  /** Причина отклонения/снятия модератором */
  moderation_note: string;
  expand?: { organization?: Org; author?: { id: string; name: string; email: string } };
}

export interface Banner {
  id: string;
  title: string;
  subtitle: string;
  image: string;
  link_url: string;
  link_post: string;
  /** #F:ID анкеты/опроса — приоритетнее link_url, но ниже link_post */
  link_form: string;
  sort_order: number;
  is_active: boolean;
}

// ---- Анкеты (survey_kit) и ответы — .agent-docs/database-guide.md §2.4–2.5 ----

/** Один вопрос анкеты (упрощённое представление для конструктора). */
export interface FormStep {
  id: string;
  text: string;
  /** Подпись под вопросом мелким шрифтом. */
  description: string;
  /** text_line | text_area | single | dropdown | multiple | scale | rating | date | time | pagebreak | note + легаси */
  type: string;
  mandatory: boolean;
  choices?: { text: string; value: string }[]; // для single/dropdown/multiple
  scaleMin?: number;
  scaleMax?: number;
  /** Лимит длины текста (символов) — показывается в приложении. */
  maxLength?: number;
  /** Границы для числового вопроса (integer). */
  minValue?: number;
  maxValue?: number;
  /** Для типа student: выбранные поля профиля (fio, group, …). */
  studentFields?: string[];
}

export interface Form {
  id: string;
  title: string;
  definition: { type: string; id: string; steps: unknown[] } | null;
  success_text: string;
  is_active: boolean;
  one_response_per_device?: boolean;
  instant_registration?: boolean;
  capacity?: number;
  /** survey | anon_survey | application; пусто = application (легаси) */
  kind?: string;
  /** Выбранные поля профиля студента: fio, group, institute, department, course */
  student_fields?: string[] | null;
  /** Публичный 6-символьный ID (для баннеров/шаринга), как post_id у постов */
  form_id?: string;
  /** Автор опроса (для самостоятельных опросов без организации) */
  author_name?: string;
  /** Обложка опроса в ленте (одна картинка, без галереи) */
  image?: string;
  /** Дата завершения опроса: прошла → архив, отвечать нельзя */
  end_date?: string;
  /** active | closed; closed = завершён вручную с итогом */
  status?: string;
  /** Итог завершённого опроса — показывается вместо формы */
  result_text?: string;
  /** Личный AI-конфиг пользователя */
  ai_config?: AiConfig | null;
}

export interface FormResponse {
  state?: string;
  ticket?: string;
  comment?: string;
  created: string;
  id: string;
  form: string;
  post: string;
  answers: Record<string, string | string[]> | null;

}

// Справочники входного опроса: институты, уровни, интересы.
export interface CatalogItem {
  id: string;
  code: string;
  category?: string;
  title: string;
  short: string;
  sort_order: number;
  is_active: boolean;
}
