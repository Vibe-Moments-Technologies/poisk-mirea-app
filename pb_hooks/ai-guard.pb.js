// ai-guard.pb.js — защита AI-настроек.
// Сотрудник организации может менять свой AI-конфиг, только если организация
// не заблокировала его (ai_locked). Staff и суперпользователь — без ограничений.

onRecordUpdateRequest((e) => {
  const col = e.record.collection().name;
  if (col !== 'users') {
    e.next();
    return;
  }
  const old = e.record.original();
  const aiChanged = JSON.stringify(e.record.get('ai_config')) !== JSON.stringify(old.get('ai_config'));
  if (!aiChanged) {
    e.next();
    return;
  }
  var isSuper = false;
  try { isSuper = e.hasSuperuserAuth() === true; } catch (err) { isSuper = false; }
  if (isSuper) {
    e.next();
    return;
  }
  const me = e.auth;
  if (!me) {
    throw new ForbiddenError('Нужно войти в систему.');
  }
  const role = me.getString('role');
  if (role === 'super_admin' || role === 'administrator') {
    e.next();
    return;
  }
  const orgId = e.record.getString('organization');
  if (!orgId) {
    throw new ForbiddenError('Организация не задана.');
  }
  const org = new DynamicModel({ locked: false });
  try {
    $app.db().newQuery('SELECT ai_locked AS locked FROM organizations WHERE id = {:id}')
      .bind({ id: orgId }).one(org);
  } catch (err) {
    org.locked = false;
  }
  if (org.locked) {
    throw new ForbiddenError('Администратор организации задал общий AI-ключ — личные настройки недоступны.');
  }
  e.next();
}, 'users');
