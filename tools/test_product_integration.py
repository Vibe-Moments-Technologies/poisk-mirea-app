"""Run against an isolated PocketBase copy, never against production."""
import json
import sys
import secrets
from concurrent.futures import ThreadPoolExecutor
import urllib.error
import urllib.parse
import urllib.request

base, email, password = sys.argv[1:4]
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
            return response.status, json.load(response)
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

form = ok('/api/collections/forms/records', 'POST', {
    'title': 'Проверочная анкета', 'kind': 'application',
    'is_active': True, 'definition': definition,
}, super_token)
answer = {'form': form['id'], 'device_id': 'integration-' + suffix,
          'answers': {'q_name': 'Тестовый студент'}}
ok('/api/collections/form_responses/records', 'POST', answer)
denied('/api/collections/form_responses/records', 'POST',
       {**answer, 'device_id': 'integration-other-' + suffix,
        'answers': {'unknown': 'Некорректный вопрос'}}, None)
denied('/api/collections/forms/records', 'POST', {
    'title': 'Нельзя автозаполнить анонимно', 'kind': 'anon_survey',
    'definition': definition,
}, super_token)
once_form = ok('/api/collections/forms/records', 'POST', {
    'title': 'Один ответ', 'kind': 'application', 'is_active': True,
    'one_response_per_device': True, 'definition': definition,
}, super_token)
once_answer = {**answer, 'form': once_form['id'], 'device_id': 'race-' + suffix}
with ThreadPoolExecutor(max_workers=8) as pool:
    statuses = list(pool.map(lambda _: call('/api/collections/form_responses/records', 'POST', once_answer)[0], range(8)))
assert sum(200 <= status < 300 for status in statuses) == 1, statuses
print('PocketBase integration: type, template, org accounts, moderation, form answers passed')
