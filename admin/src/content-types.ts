import { pbList } from './pb';
import { productSchema } from './product-schema';
import { POST_TYPES, LEGACY_POST_TYPES } from './catalogs';

export interface ContentType {
  id: string;
  code: string;
  title: string;
  section: 'events' | 'career' | 'surveys';
  is_active: boolean;
  sort_order: number;
}

export const sectionTitles: Record<ContentType['section'], string> = {
  events: 'События', career: 'Карьера', surveys: 'Опросы',
};

export function fallbackContentTypes(): ContentType[] {
  return Object.entries(productSchema.sections).flatMap(([section, value]) =>
    value.types.map((code, sort_order) => ({
      id: code, code, title: POST_TYPES[code] ?? LEGACY_POST_TYPES[code] ?? code,
      section: section as ContentType['section'], is_active: true, sort_order,
    })));
}

export async function loadContentTypes(): Promise<ContentType[]> {
  try {
    const first = await pbList<ContentType>('content_types', {sort: 'sort_order,code', perPage: 200});
    let rows = first.items;
    for (let page = 2; page <= first.totalPages; page++) {
      rows = rows.concat((await pbList<ContentType>('content_types', {sort: 'sort_order,code', perPage: 200, page})).items);
    }
    return rows.length ? rows : fallbackContentTypes();
  } catch {
    // The local console can still edit an older PocketBase deployment.
    return fallbackContentTypes();
  }
}
