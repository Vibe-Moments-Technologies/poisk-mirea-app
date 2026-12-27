import type { Form, FormResponse } from './types';
import { pbList } from './pb';

export const domains = {
  survey: {title:'Опросы', create:'Новый опрос', source:'surveys', table:'survey_answers', action:'Ответы',
    hint:'Опросы публикуются самостоятельно. Откройте опрос, чтобы увидеть распределение ответов.'},
  application: {title:'Заявки', create:'Новая заявка', source:'application_forms', table:'applications', action:'Рассмотреть заявки',
    hint:'Выберите форму в публикации. Решение и комментарий появятся у студента в разделе «Моё».'},
  registration: {title:'Регистрации', create:'Новая регистрация', source:'registration_forms', table:'registrations', action:'Участники',
    hint:'Привяжите регистрацию к событию. В событии можно включить QR-билеты. Лимит мест действует отдельно для каждого события.'},
};
export type Domain=keyof typeof domains;
export function domain(f: Pick<Form,'kind'|'instant_registration'>): Domain {
  if(f.kind==='survey'||f.kind==='anon_survey') return 'survey';
  return f.kind==='registration'||f.instant_registration?'registration':'application';
}
export const states: Record<string,string>={pending:'На рассмотрении',approved:'Одобрена',rejected:'Отклонена',confirmed:'Зарегистрирован',attended:'Посетил',cancelled:'Отменена'};

export async function entries(table:string, params:Record<string,string>) {
  const rows: FormResponse[]=[];
  for(let page=1;;page++){
    const result=await pbList<FormResponse>(table,{...params,page,sort:'-created,-id'});
    rows.push(...result.items);
    if(page>=result.totalPages) return rows;
  }
}
