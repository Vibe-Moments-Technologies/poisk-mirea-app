"""Run against an isolated PocketBase copy, never against production."""
import json
import sys
import secrets
from concurrent.futures import ThreadPoolExecutor
import urllib.error
import urllib.parse
import urllib.request

base, email, password = sys.argv[1:4]
assert base.startswith('http://127.0.0.1:')
suffix = ''.join(secrets.choice('abcdefghijklmnopqrstuvwxyz') for _ in range(6))
type_code = 'career_fair_' + suffix


def call(path, method='GET', payload=None, token=None):
    headers = {'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    body = json.dumps(payload).encode() if payload is not None else None
    request = urllib.request.Request(base + path, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return response.status, {} if response.status == 204 else json.load(response)
    except urllib.error.HTTPError as error:
        return error.code, json.load(error)


def ok(path, method='GET', payload=None, token=None):
    status, data = call(path, method, payload, token)
    assert 200 <= status < 300, (path, status, data.get('message'))
    return data


def denied(path, method, payload, token):
    status, data = call(path, method, payload, token)
    assert status in (400, 403, 404), (path, status, data.get('message'))


super_auth = ok('/api/collections/_superusers/auth-with-password', 'POST',
                {'identity': email, 'password': password})
super_token = super_auth['token']
super_id = super_auth['record']['id']

for group_name in ('БИСО-02-23', 'DEMO-01-24', 'DEMO-02-25'):
    groups = ok('/api/collections/academic_groups/records?' +
                urllib.parse.urlencode({'filter': f'name="{group_name}"'}))
    assert len(groups['items']) == 1, (group_name, groups)
    assert groups['items'][0]['institute_code'] == 'ikb'
    assert groups['items'][0]['level_code'] == 'bachelor'

mapping=dict(name='DEMOIMPORT',institute_code='ikb',department='Кафедра',direction='Тест',level_code='bachelor')
endpoint='/api/academic/import'
denied(endpoint,'POST',{'rows':[mapping]},None)
denied(endpoint,'POST',{'rows':[mapping,mapping]},super_token)
def imported():
    return ok('/api/collections/academic_groups/records?'+urllib.parse.urlencode({'filter':'name="DEMOIMPORT"'}))['items']
assert not imported()
for direction in ['Тест','Новое']:
    ok(endpoint,'POST',{'rows':[{**mapping,'direction':direction}]},super_token)
    assert imported()[0]['direction']==direction
ok('/api/collections/academic_groups/records/'+imported()[0]['id'],'DELETE',None,super_token)

type_row = ok('/api/collections/content_types/records', 'POST',
              {'code': type_code, 'title': 'Карьерная ярмарка', 'section': 'events', 'is_active': True}, super_token)
collection = ok('/api/collections/posts', token=super_token)
type_field = next(field for field in collection['fields'] if field['name'] == 'type')
assert type_code in type_field['values']
denied('/api/collections/content_types/records/' + type_row['id'], 'PATCH',
       {'code': 'rewritten'}, super_token)

definition = {'type': 'ordered', 'id': 'test', 'steps': [
    {'id': 'q_name', 'content': [{'type': 'text', 'text': 'ФИО'}],
     'isMandatory': True, 'answerFormat': {'type': 'text', 'profileField': 'fio'}}]}
template = ok('/api/collections/form_templates/records', 'POST',
              {'title': 'Проверочный шаблон', 'owner': super_id, 'definition': definition}, super_token)
assert template['owner'] == super_id

organization = ok('/api/collections/organizations/records', 'POST',
                  {'name': 'Проверочная организация', 'type': 'partner'}, super_token)
org_id = organization['id']
admin = ok('/api/collections/users/records', 'POST', {
    'email': 'v2-org-admin-' + suffix + '@example.invalid', 'password': password,
    'passwordConfirm': password, 'role': 'org_admin', 'organization': org_id, 'is_active': True,
}, super_token)
org_auth = ok('/api/collections/users/auth-with-password', 'POST',
              {'identity': admin['email'], 'password': password})
org_token = org_auth['token']
member = ok('/api/collections/users/records', 'POST', {
    'email': 'v2-org-member-' + suffix + '@example.invalid', 'password': password,
    'passwordConfirm': password, 'role': 'org_admin', 'organization': org_id,
}, org_token)
assert member['role'] == 'org_member' and member['organization'] == org_id
denied('/api/collections/posts/records', 'POST', {
    'title': 'Нельзя публиковать сразу', 'type': type_code,
    'status': 'published', 'organization': org_id,
}, org_token)
post = ok('/api/collections/posts/records', 'POST', {
    'title': 'На модерации', 'type': type_code,
    'status': 'pending_review', 'organization': org_id,
}, org_token)
assert post['status'] == 'pending_review' and post['author'] == admin['id']
denied('/api/collections/posts/records/' + post['id'], 'PATCH', {'status': 'published'}, org_token)

moderator = ok('/api/collections/users/records', 'POST', {
    'email': 'v2-moderator-' + suffix + '@example.invalid', 'password': password,
    'passwordConfirm': password, 'role': 'moderator', 'is_active': True,
}, super_token)
mod_auth = ok('/api/collections/users/auth-with-password', 'POST',
              {'identity': moderator['email'], 'password': password})
published = ok('/api/collections/posts/records/' + post['id'], 'PATCH',
               {'status': 'published'}, mod_auth['token'])
assert published['status'] == 'published'
assert published['published_at']
denied('/api/collections/posts/records/' + post['id'], 'PATCH',
       {'title': 'Обход модерации'}, org_token)

def create_form(source, kind, **extra):
    return ok('/api/collections/'+source+'/records', 'POST', {
        'title': 'Проверка', 'kind': kind, 'is_active': True,
        'definition': definition, **extra}, mod_auth['token'])

def link(form, qr=False):
    return ok('/api/collections/posts/records/'+post['id'], 'PATCH',
              {'form': form['id'], 'issue_qr': qr}, mod_auth['token'])

def answer(form):
    return {'form': form['id'], 'device_id': 'integration-'+suffix,
            'answers': {'q_name':'Студент'}, 'post':post['id']}

api='/api/participation/'
form=create_form('application_forms','application')
link(form)
denied(api+'survey_answers','POST',answer(form),None)
denied(api+'applications','POST',{**answer(form),'post':''},None)
denied(api+'applications','POST',{**answer(form),'answers':{'unknown':'x'}},None)
r=ok(api+'applications','POST',{**answer(form),'state':'approved'})
assert r['state']=='pending'
ref={'id':r['id'],'receipt':r['receipt']}
denied(api+'applications/status','POST',{**ref,'receipt':'bad'},None)
denied(api+'applications/review','POST',{'id':r['id'],'state':'approved'},None)
ok(api+'applications/review','POST',{'id':r['id'],'state':'approved','comment':'Добро пожаловать'},org_token)
assert ok(api+'applications/status','POST',ref)['state']=='approved'
assert not ok('/api/collections/applications/records')['items']
ok('/api/collections/form_responses/records','POST',answer(form))
denied('/api/collections/surveys/records','POST',{'title':'Анонимно','kind':'anon_survey','definition':definition},super_token)
survey=create_form('surveys','survey',one_response_per_device=True)
with ThreadPoolExecutor(max_workers=5) as pool:
    statuses=list(pool.map(lambda _:call(api+'survey_answers','POST',{**answer(survey),'post':''})[0],range(5)))
assert statuses.count(200)==1,statuses
optional=create_form('registration_forms','registration',definition={'steps':[{'id':'ask','isMandatory':False,'answerFormat':{'type':'text'}}]})
link(optional)
plain=ok(api+'registrations','POST',{**answer(optional),'answers':{}})
assert plain['state']=='confirmed' and not plain.get('ticket')
denied(api+'registrations/check-in','POST',{'id':plain['id'],'ticket':'invalid'},mod_auth['token'])
ok(api+'registrations/cancel','POST',{'id':plain['id'],'receipt':plain['receipt']})
reg=create_form('registration_forms','registration',capacity=1)
link(reg, qr=True)
denied(api+'registrations','POST',{**answer(reg),'answers':{}},None)
r=ok(api+'registrations','POST',answer(reg))
assert r['state']=='confirmed' and r['ticket']
path='/api/forms/responses-count/'+reg['id']+'?post='+post['id']
assert ok(path)=={'count':1,'capacity':1}
ok(api+'registrations/cancel','POST',{'id':r['id'],'receipt':r['receipt']})
assert ok(path)['count']==0
def reserve(i):
    return call(api+'registrations','POST',{**answer(reg),'device_id':suffix+str(i)})
with ThreadPoolExecutor(max_workers=5) as pool:
    results=list(pool.map(reserve,range(5)))
assert sorted(c for c,_ in results)==[200,400,400,400,400],results
r=next(data for code,data in results if code==200)
link(reg, qr=False)
scan={'id':r['id'],'ticket':r['ticket']}
denied(api+'registrations/check-in','POST',scan,None)
ok(api+'registrations/check-in','POST',scan,mod_auth['token'])
denied(api+'registrations/check-in','POST',scan,mod_auth['token'])
denied(api+'registrations/cancel','POST',{'id':r['id'],'receipt':r['receipt']},None)
print('PocketBase integration: roles, moderation, legacy, review, status, last seat, cancellation, check-in OK')
