// Hooks enforce policy even when a client bypasses the web console.
onRecordAuthRequest((e) => {
  if (!e.record.getBool('is_active')) throw new ForbiddenError('Аккаунт деактивирован.');
  e.next();
}, 'users');

onRecordCreateRequest((e) => {
  if (e.hasSuperuserAuth()) { e.next(); return; }
  const policy = require(__hooks + '/lib/access.js');
  const actor = e.auth ? e.auth.publicExport() : null;
  if (!actor) throw new ForbiddenError('Нужен вход.');
  if (actor.role === 'org_admin') {
    e.record.set('role', 'org_member');
    e.record.set('organization', actor.organization);
    e.record.set('can_publish', false);
    e.record.set('can_withdraw', false);
    e.record.set('can_delete_posts', false);
  }
  e.record.set('is_active', true);
  e.record.set('must_change_password', true);
  e.record.set('profile_completed', false);
  try { policy.userWrite(actor, null, e.record.publicExport()); }
  catch (error) { throw new ForbiddenError(String(error.message)); }
  e.next();
}, 'users');

onRecordUpdateRequest((e) => {
  if (e.hasSuperuserAuth()) { e.next(); return; }
  const policy = require(__hooks + '/lib/access.js');
  try { policy.userWrite(e.auth ? e.auth.publicExport() : null, e.record.original().publicExport(), e.record.publicExport()); }
  catch (error) { throw new ForbiddenError(String(error.message)); }
  if (e.record.getString('password')) e.record.set('must_change_password', false);
  e.next();
}, 'users');

onRecordDeleteRequest((e) => {
  if (e.hasSuperuserAuth()) { e.next(); return; }
  const policy = require(__hooks + '/lib/access.js');
  try { policy.userWrite(e.auth ? e.auth.publicExport() : null, e.record.publicExport(), e.record.publicExport()); }
  catch (error) { throw new ForbiddenError(String(error.message)); }
  if (e.auth.id === e.record.id) throw new ForbiddenError('Нельзя удалить собственную учётную запись.');
  e.next();
}, 'users');

onRecordCreateRequest((e) => {
  if (e.hasSuperuserAuth()) { e.next(); return; }
  const policy = require(__hooks + '/lib/access.js');
  if (!e.auth) throw new ForbiddenError('Нужен вход.');
  e.record.set('author', e.auth.id);
  try { policy.postWrite(e.auth.publicExport(), null, e.record.publicExport()); }
  catch (error) { throw new ForbiddenError(String(error.message)); }
  if (e.record.getString('status') === 'published' && !e.record.getString('published_at')) {
    e.record.set('published_at', new Date().toISOString());
  }
  e.next();
}, 'posts');

onRecordUpdateRequest((e) => {
  if (e.hasSuperuserAuth()) { e.next(); return; }
  const policy = require(__hooks + '/lib/access.js');
  try { policy.postWrite(e.auth ? e.auth.publicExport() : null, e.record.original().publicExport(), e.record.publicExport()); }
  catch (error) { throw new ForbiddenError(String(error.message)); }
  if (e.record.getString('status') === 'published' && !e.record.getString('published_at')) {
    e.record.set('published_at', new Date().toISOString());
  }
  e.next();
}, 'posts');
