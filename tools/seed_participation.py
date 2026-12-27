"""One-off, additive demo for an offline PocketBase directory. Run with PB stopped."""
import argparse
import datetime as dt
import json
from pathlib import Path
import secrets
import shutil
import sqlite3

def question(key, title, kind='text', choices=(), required=True, **opts):
    if choices:
        opts['textChoices'] = [dict(value=v, text=v) for v in choices]
    return dict(id=key, content=[dict(type='text', text=title)], isMandatory=required,
                answerFormat=dict(type=kind, **opts))

name = question('name','Как к вам обращаться?',profileField='fio',maxLength=100)
group = question('group','Учебная группа',profileField='group')
why = question('why','Почему хотите участвовать?',maxLines=4,maxLength=500)
rate = question('rate','Ваша оценка','scale',style='stars',scaleMin=1,scaleMax=5)
idea = question('idea','Что ещё стоит учесть?',required=False,maxLines=3,maxLength=300)
polls = [
    ('Куда поставить новые зарядки?', 'anon_survey',
     [question('zone','Где чаще всего не хватает розетки?', 'single',['Коворкинг','Библиотека','Холл']),idea],
     [{'zone':v} for v in ['Холл','Коворкинг','Коворкинг','Библиотека','Коворкинг']]),
    ('Мастерские следующего семестра', 'survey',
     [group,question('topics','Что хотите попробовать?', 'multiple',['Мобильная разработка','Дизайн','Анализ данных','Робототехника']),
      question('when','Когда удобнее?', 'single',['После пар','В субботу'],style='dropdown')],
     [{'group':'БИСО-02-23','topics':['Дизайн','Робототехника'],'when':'После пар'}]),
    ('Как прошла неделя науки?', 'anon_survey',[rate,idea],[{'rate':i} for i in [5,4,4,5,3,5,5]]),
    ('Большая перемена: ваше мнение', 'anon_survey',
     [question('length','Сколько минут нужно на обед?', 'integer',minValue=10,maxValue=90),
      question('queue','Успеваете пообедать между парами?', 'bool')],[]),
    ('Итоги голосования за формат киноклуба', 'anon_survey',
     [question('vote','Какой формат выбираете?', 'single',['Кино и обсуждение','Короткий метр'])],
     [{'vote':v} for v in ['Кино и обсуждение']*4+['Короткий метр']]),
]
# title, category, days from launch, venue, audience tags, description, questions, capacity (None = selection)
events = [
    ('Ночной турнир по баскетболу','event',3,'offline','спорт','Собираемся в игровом зале за 20 минут до начала. Приходите в сменной обуви.',
     [name,group,question('role','Ваша роль','single',['Участник','Болельщик'])],24),
    ('Стажировка в команде мобильной разработки','internship',16,'hybrid','разработка','За шесть недель соберём прототип студенческого сервиса. Расскажите, что уже умеете.',
     [name,group,question('stack','Знакомые технологии','multiple',['Dart','Kotlin','Swift','TypeScript']),why],None),
    ('Музыка во дворе: открытая сцена','event',6,'offline','музыка','Вечер студенческих групп. При входе покажите билет из раздела «Моё».',
     [name,question('track','Какую песню добавить в плейлист?',required=False)],0),
    ('Открытая лаборатория робототехники','event',2,'offline','наука','Соберём и запустим робота за одну встречу. В группе до трёх участников.',
     [name,group],3),
    ('Команда волонтёров фестиваля','project',11,'offline','волонтёрство','Выберите направление и расскажите о своём опыте. Ответ куратора появится в разделе «Моё».',
     [name,group,question('team','Какую зону выберете?', 'single',['Сцена','Навигация','Встреча гостей']),why],None),
    ('Портфолио дизайнера: разбор работ','event',4,'online','дизайн','Камерный разбор портфолио с наставником. Группа собрана.',
     [name],2),
    ('Младший аналитик данных','vacancy',22,'online','аналитика','Проектная работа с гибким графиком. После отбора пригласим на короткую встречу.',
     [name,group,question('day','Удобная дата собеседования','date'),question('time','Время по Москве','time'),why],None),
    ('Грант на студенческий проект','scholarship',12,'hybrid','наука','Опишите идею проекта и состав команды. Заявки рассматривает экспертная комиссия.',
     [name,group,question('count','Сколько человек в команде?', 'integer',minValue=1,maxValue=6),why],None),
    ('Вебинар о первой практике','event',9,'online','карьера','Поговорим о практике, резюме и первой встрече с работодателем. Запись без ограничения мест.',
     [question('ask','Что спросить у наставника?',required=False)],0),
]

def seed(root):
    db = sqlite3.connect(f'file:{root}/data.db?mode=rw',uri=True)
    db.row_factory = sqlite3.Row
    now = dt.datetime.now(dt.timezone.utc)
    def date(days):
        return (now+dt.timedelta(days=days)).strftime('%Y-%m-%d 17:00:00.000Z')
    def insert(table, key, **data):
        rid = 'ikbdemo'+key.zfill(8)
        row = dict(id=rid,**data)
        db.execute(f'INSERT INTO {table} ('+','.join(row)+') VALUES ('+','.join(['?']*len(row))+')',
                   [json.dumps(v,ensure_ascii=False) if isinstance(v,(list,dict)) else v for v in row.values()])
        return rid
    def form(table, i, title, kind, steps, days, **extra):
        return insert(table,'f'+str(i),title=title,kind=kind,form_id=f'DF{i:04d}',
                      definition=dict(type='ordered',id='demo',steps=steps),
                      end_date=date(days),is_active=True,status='closed' if days<0 else 'active',
                      one_response_per_device=True,author_name='Демо · ИКБ',**extra)
    def row(table,i,j,form_id,answers,**extra):
        insert(table,'r'+str(i*100+j),form=form_id,answers=answers,created=date(-1),**extra)
    ids = {x[0]:x[1] for x in db.execute('select name,id from _collections')}
    def photo(src, dest, name):
        if src.is_file():
            dest.mkdir(parents=True,exist_ok=True)
            if not (dest/name).exists():
                shutil.copyfile(src,dest/name)
            return name
        return ''
    storage = root/'storage'
    with db:
        # Keep pre-split cover files readable under both collection paths.
        for r in db.execute("SELECT id,image FROM surveys WHERE image!=''"):
            file = Path(r['image']).name
            photo(storage/ids['forms']/r['id']/file,storage/ids['surveys']/r['id'],file)
        if db.execute("SELECT 1 FROM forms WHERE id='ikbdemo000000f1'").fetchone():
            print('Demo already installed')
            return
        for i,(title,kind,steps,samples) in enumerate(polls,1):
            f=form('surveys',i,title,kind,steps,-2 if i==5 else 7+i,
                   result_text='Четыре из пяти участников выбрали кино с обсуждением. Спасибо за голоса!' if i==5 else '',
                   success_text='Спасибо за участие в демонстрационном опросе!')
            for j,answers in enumerate(samples):
                row('survey_answers',i,j,f,answers)
        for i,(title,category,days,mode,tag,description,steps,limit) in enumerate(events,11):
            ticket = limit is not None
            career = category in ('internship','vacancy')
            f=form('registration_forms' if ticket else 'application_forms',i,title,
                   'registration' if ticket else 'application',steps,days if career else days-1,
                   success_text='Регистрация доступна в «Моё».' if ticket else 'Статус демозаявки доступен в «Моё».',
                   **({'capacity':limit} if ticket else {}))
            org=db.execute("select id from organizations where type=? order by id limit 1",('partner' if career else 'university_dept',)).fetchone()
            p=insert('posts','p'+str(i),post_id=f'DP{i:04d}',title=title,type=category,format=mode,
                     author_name='Демо · ИКБ',status='published',form=f,issue_qr=ticket and i!=19,organization=org[0] if org else '',
                     description='**Демонстрация.** Это учебный пример. Используйте вымышленные данные.\n\n'+description,
                     published_at=date(-1),start_date=date(-1 if career else days),end_date=date(days) if career else date(days).replace('17:00','20:00'),
                     tags=[tag,'демо'],campuses=[] if mode=='online' else ['vernadsky78'],priority_weight=23-i)
            # Only reuse covers from the project's original demonstration posts.
            srcid={11:'PDVCC3',12:'VBJCGD',13:'KFJ9B7',17:'ZEF5Z7'}.get(i)
            src=db.execute("select id,image from posts where post_id=? and title like 'Тестовые:%'",(srcid,)).fetchone()
            if src and src['image']:
                file=Path(src['image']).name
                cover=photo(storage/ids['posts']/src['id']/file,storage/ids['posts']/p,file)
                db.execute('update posts set image=? where id=?',(cover,p))
            for j in range((0 if i==19 else 2) if ticket else 3):
                answers={}
                for q in steps:
                    af=q['answerFormat']
                    key=q['id']
                    choices=af.get('textChoices',[])
                    if choices:
                        v=choices[j%len(choices)]['value']
                        answers[key]=[v] if af['type']=='multiple' else v
                    elif q['isMandatory']:
                        answers[key]={'name':f'Демо Участник {j+1}', 'group':'БИСО-02-23','day':date(4)[:10],
                                      'time':'15:00','count':j+1,'why':'Хочу попробовать себя в командном проекте.'}[key]
                if ticket:
                    row('registrations',i,j,f,answers,post=p,state=('attended' if i==11 and j==0 else 'cancelled' if i==13 and j==0 else 'confirmed'),ticket=secrets.token_hex(8))
                else:
                    row('applications',i,j,f,answers,post=p,state=['pending','approved','rejected'][j],
                        comment=['','Приглашаем на встречу','Набор завершён'][j])
        assert db.execute('pragma integrity_check').fetchone()[0]=='ok'
    print('Demo installed: 5 surveys, 4 application forms, 5 registration forms')

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--offline-demo-dir',type=Path,required=True)
    seed(parser.parse_args().offline_demo_dir.resolve())
