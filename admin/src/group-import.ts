export const header = 'Код;Институт;Кафедра;Направление;Уровень';
type Ref = {code:string; title:string; short?:string};

export function readGroups(text:string, institutes:Ref[], levels:Ref[]) {
  const lines = text.trim().split(/\r?\n/);
  const sep = [';',',','\t'].find(s=>lines[0].includes(s));
  if(!sep || lines.length<2 || lines.length>1001) throw Error('Используйте шаблон и от 1 до 1000 строк');
  const split = (line:string) => {
    const cells:string[]=[];
    let value='', quoted=false;
    for(let i=0;i<line.length;i++) {
      if(line[i]==='"') {
        if(quoted && line[i+1]==='"') { value+='"'; i++; }
        else quoted=!quoted;
      } else if(line[i]===sep && !quoted) {cells.push(value.trim()); value='';}
      else value+=line[i];
    }
    if(quoted) throw Error('Проверьте кавычки. Переносы внутри ячейки не поддерживаются.');
    return [...cells,value.trim()];
  };
  if(split(lines[0]).join(';')!==header) throw Error('Заголовки должны совпадать с шаблоном');
  const seen=new Set<string>();
  return lines.slice(1).map((line,i)=>{
    const cells=split(line);
    const [code,institute,department,direction,level]=cells;
    const name=code.toUpperCase();
    const lookup=(refs:Ref[],v:string)=>refs.find(r=>[r.code,r.short,r.title].some(x=>x && x.toLowerCase()===v?.toLowerCase()))?.code.toLowerCase();
    const institute_code=lookup(institutes,institute),level_code=lookup(levels,level);
    const problem = cells.length!==5 ? 'нужно пять столбцов' :
      !/^[А-ЯA-Z0-9]{1,30}$/.test(name) ? 'нужен код без номера и года' :
      seen.has(name) ? 'повтор кода '+name :
      !institute_code ? 'неизвестный институт' : !level_code ? 'неизвестный уровень' :
      !department || !direction || department.length>160 || direction.length>160 ? 'проверьте кафедру и направление' : '';
    if(problem) throw Error('Строка '+(i+2)+' — '+problem);
    seen.add(name);
    return {name,institute_code,department,direction,level_code};
  });
}
