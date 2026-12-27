const fields = ['fio', 'group', 'birth_date', 'gender', 'institute', 'department', 'direction', 'level', 'course', 'semester'];
const supported = ['text', 'single', 'multiple', 'bool', 'scale', 'date', 'time', 'integer', 'student', 'note', 'pagebreak', 'instruction'];
function object(value) {
  if (typeof value === 'string') return JSON.parse(value);
  return value;
}
function definition(raw, kind) {
  const def = object(raw);
  if (!def || !Array.isArray(def.steps)) throw Error('Нужен список вопросов.');
  const ids = {};
  def.steps.forEach(step => {
    if (!step.id || ids[step.id]) throw Error('Идентификаторы вопросов должны быть уникальны.');
    ids[step.id] = true;
    const af = step.answerFormat || {};
    if (af.type && supported.indexOf(af.type) < 0) throw Error('Неизвестный тип вопроса.');
    if (af.profileField && fields.indexOf(af.profileField) < 0) throw Error('Неизвестное поле профиля.');
    if (af.profileField && af.type !== (af.profileField === 'birth_date' ? 'date' : af.profileField === 'gender' ? 'single' : 'text')) {
      throw Error('Тип вопроса не соответствует полю профиля.');
    }
    if (kind === 'anon_survey' && (af.profileField || af.type === 'student')) throw Error('Анонимный опрос не может запрашивать профиль.');
  });
  return def;
}
function filled(value) {
  return value !== undefined && value !== null && (typeof value !== 'string' || value.trim() !== '') && (!Array.isArray(value) || value.length > 0);
}
function answers(raw, kind, rawAnswers) {
  const def = definition(raw, kind);
  const data = object(rawAnswers);
  if (!data || Array.isArray(data) || typeof data !== 'object') throw Error('Некорректные ответы.');
  const allowed = Object.create(null);
  def.steps.forEach(step => {
    const af = step.answerFormat || {};
    if (!af.type || ['note', 'pagebreak', 'instruction'].indexOf(af.type) >= 0) return;
    allowed[step.id] = true;
    const v = data[step.id];
    if (step.isMandatory && !filled(v)) throw Error('Заполните обязательные вопросы.');
    if (!filled(v)) return;
    if (af.type === 'student') {
      if (typeof v !== 'object' || Array.isArray(v)) throw Error('Некорректные данные студента.');
      if (Object.keys(v).some(k => (af.fields || []).indexOf(k) < 0)) throw Error('Лишнее поле профиля.');
      if (step.isMandatory && (af.fields || []).some(k => !filled(v[k]))) throw Error('Заполните все поля студента.');
    } else if (['text', 'date', 'time', 'single', 'bool'].indexOf(af.type) >= 0 && typeof v !== 'string') {
      throw Error('Неверный тип ответа.');
    }
    if (af.maxLength && typeof v === 'string' && v.length > af.maxLength) throw Error('Ответ слишком длинный.');
    if (af.type === 'multiple' && !Array.isArray(v)) throw Error('Нужен список выбранных ответов.');
    if (af.type === 'single' || af.type === 'multiple') {
      const choices = (af.textChoices || []).map(c => c.value || c.text);
      const selected = af.type === 'single' ? [v] : v;
      if (selected.some(x => choices.indexOf(x) < 0)) throw Error('Выбран неизвестный вариант.');
    }
    if (af.type === 'integer' || af.type === 'scale') {
      if (!Number.isFinite(Number(v)) || !Number.isInteger(Number(v))) throw Error('Нужно целое число.');
      const min = af.type === 'scale' ? af.scaleMin : af.minValue;
      const max = af.type === 'scale' ? af.scaleMax : af.maxValue;
      if (min != null && Number(v) < min || max != null && Number(v) > max) throw Error('Число вне диапазона.');
    }
    if (af.profileField === 'birth_date' && (!/^\d{4}-\d{2}-\d{2}$/.test(v) || !Number.isFinite(Date.parse(v)) || Date.parse(v) > Date.now())) throw Error('Проверьте дату рождения.');
  });
  if (Object.keys(data).some(k => !allowed[k])) throw Error('Ответ содержит неизвестный вопрос.');
}
function purpose(kind, instant) {
  if (kind === 'registration' || (kind === 'application' && instant)) return 'registration';
  if (kind === 'application' || !kind) return 'application';
  if (kind !== 'survey' && kind !== 'anon_survey') throw Error('Неизвестный тип формы.');
  if (instant) throw Error('Автоматическая регистрация недоступна для опросов.');
  return 'survey';
}

function checkLink(form, post, section) {
  const target = purpose(form.kind, form.instant_registration);
  if (post) {
    if (post.form !== form.id || (section === 'surveys') !== (target === 'survey')) {
      throw Error('Форма не соответствует публикации.');
    }
    if (target === 'registration' && section !== 'events') {
      throw Error('Для вакансий и стажировок выберите заявку без автоматической регистрации.');
    }
  } else if (target !== 'survey') {
    throw Error('Откройте заявку из карточки публикации.');
  }
  return target;
}

function sectionOf(app, post) {
  if (!post) return '';
  return app.findFirstRecordByFilter('content_types','code = {:code}',{code:post.type}).getString('section');
}

function checkPost(e) {
  const post = e.record.publicExport();
  if (!post.form) return;
  checkLink(e.app.findRecordById('forms', post.form).publicExport(), post, sectionOf(e.app,post));
}

module.exports = {definition, answers, purpose, checkLink, checkPost, sectionOf};
