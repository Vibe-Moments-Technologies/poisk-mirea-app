import type { FormStep } from './types';

const profile = (field: string, text: string): Partial<FormStep> => ({type:'profile_' + field, text, mandatory:true});
export const formTemplates: Record<string, {title:string; steps:Partial<FormStep>[]}> = {
  registration: {title:'Регистрация на мероприятие', steps:[
    profile('fio','ФИО'), profile('group','Учебная группа'),
    {type:'text_area',text:'Комментарий организатору',mandatory:false,maxLength:500},
  ]},
  feedback: {title:'Обратная связь', steps:[
    {type:'rating',text:'Как вы оцениваете мероприятие?',mandatory:true,scaleMin:1,scaleMax:5},
    {type:'text_area',text:'Что можно улучшить?',mandatory:false,maxLength:1000},
  ]},
  career: {title:'Заявка на стажировку',steps:[
    profile('fio','ФИО'),profile('group','Учебная группа'),
    {type:'text_area',text:'Расскажите о вашем опыте и интересах',mandatory:true,maxLength:2000},
    {type:'text_line',text:'Контакт для обратной связи',mandatory:true,maxLength:200},
  ]},
};
export function instantiateTemplate(key:string):FormStep[] {
  return (formTemplates[key]?.steps ?? []).map(step => ({
    id:'q_' + crypto.randomUUID().replace(/-/g,''),description:'',mandatory:false,
    text:'',type:'text_line',...step,
  }));
}
