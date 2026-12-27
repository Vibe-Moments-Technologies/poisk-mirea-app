import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { mdToHtml, safeWebUrl } from '../admin/src/ui.ts';

test('markdown preview escapes stored HTML and rejects attribute injection', () => {
  const html = mdToHtml('<img src=x onerror=alert(1)> [open](https://safe.example/a?x=1&y=2) [bad](https://x.test/" onmouseover="alert(1))');
  assert.match(html, /&lt;img src=x onerror=alert\(1\)&gt;/);
  assert.match(html, /href="https:\/\/safe\.example\/a\?x=1&amp;y=2"/);
  assert.doesNotMatch(html, /href="https:\/\/x\.test\/" onmouseover=/);
  assert.match(html, /\[bad\]/);
});

test('only absolute HTTP(S) links can reach href/src attributes', () => {
  assert.equal(safeWebUrl('https://example.com/a'), 'https://example.com/a');
  assert.equal(safeWebUrl('http://example.com'), 'http://example.com/');
  for (const value of ['javascript:alert(1)', 'data:text/html,x', '//example.com', 'https://user:pass@example.com', 'not a url']) {
    assert.equal(safeWebUrl(value), null, value);
  }
});

test('console tokens are session scoped and legacy persistent copies are removed', async () => {
  const pb = await readFile(new URL('../admin/src/pb.ts', import.meta.url), 'utf8');
  assert.match(pb, /sessionStorage\.setItem\(TOKEN_KEY, token\)/);
  assert.match(pb, /localStorage\.removeItem\(k\)/);
});

test('favorite writes require a device key and use idempotent database state', async () => {
  const hook = await readFile(new URL('../pb_hooks/metrics.pb.js', import.meta.url), 'utf8');
  const app = await readFile(new URL('../app/lib/data/metrics.dart', import.meta.url), 'utf8');
  const migration = await readFile(new URL('../pocketbase/pb_migrations/1796600500_security_hardening.js', import.meta.url), 'utf8');
  assert.match(hook, /X-Visitor-Id/);
  assert.match(hook, /INSERT OR IGNORE INTO metric_events/);
  assert.match(hook, /DELETE FROM metric_events WHERE post_id = \{:p\} AND visitor = \{:v\} AND kind = 'favorite'/);
  assert.match(hook, /kind = 'view' AND created_at/);
  assert.match(app, /visitorId: _store\.deviceId/);
  assert.match(migration, /metric_favorite_added/);
});

import {readGroups,header} from '../admin/src/group-import.ts';
test('Group import validates the entire file before upload',()=>{
  const read=text=>readGroups(text,[{code:'IKB',short:'ИКБ'}],[{code:'specialist',title:'Специалитет'}]);
  const row='бисо;ИКБ;"Кафедра; ИБ";ИБ;Специалитет';
  assert.equal(read(header+'\n'+row)[0].institute_code,'ikb');
  assert.equal(read((header+'\n'+row).replaceAll(';','\t'))[0].name,'БИСО');
  assert.throws(()=>read(header+'\n'+row+'\n'+row),/повтор/);
  assert.throws(()=>read(header+'\n'+row.replace('ИКБ','???')),/институт/);
});
