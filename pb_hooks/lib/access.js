// Pure policy shared by PocketBase hooks and the regression checks.
const staff = ['super_admin', 'administrator', 'moderator'];
const managers = ['super_admin', 'administrator'];
const organizationRoles = ['org_admin', 'org_member'];
const roles = staff.concat(organizationRoles);

function active(actor) {
  if (!actor || !actor.is_active || roles.indexOf(actor.role) < 0) throw Error('Нужна активная учётная запись сотрудника.');
}
function userWrite(actor, before, after) {
  active(actor);
  if (roles.indexOf(after.role) < 0) throw Error('Неизвестная роль.');
  if (organizationRoles.indexOf(after.role) >= 0 && !after.organization) throw Error('Укажите организацию сотрудника.');
  const own = before && before.id === actor.id;
  const protectedFields = ['role', 'organization', 'is_active', 'can_publish', 'can_withdraw', 'can_delete_posts'];
  const changed = !before || protectedFields.some(k => before[k] !== after[k]);
  if (own && changed) throw Error('Нельзя менять собственные полномочия.');
  if (before && own && !changed) return;
  if (actor.role === 'super_admin') return;
  if (managers.indexOf(after.role) >= 0 || before && managers.indexOf(before.role) >= 0) throw Error('Этой учётной записью управляет супер-администратор.');
  if (actor.role === 'administrator') return;
  if (actor.role === 'org_admin' && actor.organization && after.organization === actor.organization && after.role === 'org_member' &&
      (!before || before.organization === actor.organization && before.role === 'org_member')) return;
  throw Error('Можно управлять только сотрудниками своей организации.');
}
function postWrite(actor, before, after) {
  active(actor);
  const isStaff = staff.indexOf(actor.role) >= 0;
  if (!isStaff) {
    if (!actor.organization || after.organization !== actor.organization ||
        before && before.organization !== actor.organization) throw Error('Чужая организация.');
    if (after.author !== (before ? before.author : actor.id)) throw Error('Автор не может быть подменён.');
    if (actor.role === 'org_member' && after.author !== actor.id) throw Error('Можно менять только свои публикации.');
  }
  if (!before) {
    if (['draft', 'pending_review'].indexOf(after.status) < 0 && !(isStaff && after.status === 'published')) throw Error('Сначала отправьте материал на модерацию.');
    return;
  }
  if (isStaff) {
    if (['draft', 'pending_review', 'reviewed_ready', 'published', 'rejected', 'withdrawn'].indexOf(after.status) < 0) throw Error('Неизвестный статус.');
    if (['rejected', 'withdrawn'].indexOf(after.status) >= 0 && !after.moderation_note) throw Error('Укажите причину решения.');
    return;
  }
  if (after.status === 'published') throw Error('Публикацию и правки опубликованного материала подтверждает модератор ИКБ.');
  if (['draft', 'pending_review'].indexOf(after.status) < 0) throw Error('Отправьте материал на модерацию или сохраните черновик.');
}
module.exports = {active, userWrite, postWrite, staff, managers};
