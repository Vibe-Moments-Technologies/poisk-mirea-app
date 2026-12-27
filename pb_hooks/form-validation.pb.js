// Semantics are explicit. Anonymous surveys must never request profile fields.
onRecordCreateRequest((e) => {
  const validation = require(__hooks + '/lib/form-validation.js');
  try {
    validation.purpose(e.record.getString('kind'), e.record.getBool('instant_registration'));
    validation.definition(e.record.getString('definition'), e.record.getString('kind'));
  } catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'forms');

onRecordUpdateRequest((e) => {
  const original = e.record.original();
  const oldKind = original.getString('kind') || 'application';
  if (oldKind !== (e.record.getString('kind') || 'application') ||
      original.getBool('instant_registration') !== e.record.getBool('instant_registration')) {
    const linked = new DynamicModel({n: 0});
    e.app.db().newQuery('SELECT (EXISTS(SELECT 1 FROM posts WHERE form={:id}) OR EXISTS(SELECT 1 FROM form_responses WHERE form={:id})) AS n')
      .bind({id: e.record.id}).one(linked);
    if (linked.n) throw new BadRequestError('У формы уже есть публикации или ответы. Создайте новую форму.');
  }
  const validation = require(__hooks + '/lib/form-validation.js');
  try {
    validation.purpose(e.record.getString('kind'), e.record.getBool('instant_registration'));
    validation.definition(e.record.getString('definition'), e.record.getString('kind'));
  } catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'forms');

onRecordCreateRequest((e) => {
  let form;
  try { form = e.app.findRecordById('forms', e.record.getString('form')); }
  catch (_) { throw new BadRequestError('Анкета не найдена.'); }
  if (!form.getBool('is_active')) throw new BadRequestError('Анкета недоступна.');
  const validation = require(__hooks + '/lib/form-validation.js');
  try {
    const postId = e.record.getString('post');
    const post = postId ? e.app.findRecordById('posts', postId).publicExport() : null;
    if (post && (post.status !== 'published' || Date.parse(post.published_at) > Date.now() ||
        Date.parse(post.end_date) < Date.now())) throw Error('Приём заявок завершён.');
    const purpose = validation.checkLink(form.publicExport(), post, validation.sectionOf(e.app, post));
    e.record.set('purpose', purpose);
    e.record.set('registered', purpose === 'application' && form.getBool('instant_registration'));
    validation.answers(form.getString('definition'), form.getString('kind'), e.record.getString('answers'));
  } catch (error) { throw new BadRequestError(String(error.message)); }
  if (form.getBool('one_response_per_device') && !e.record.getString('device_id')) {
    throw new BadRequestError('Не указан идентификатор устройства.');
  }
  e.next();
}, 'form_responses');

onRecordCreateRequest((e) => {
  try { require(__hooks + '/lib/form-validation.js').checkPost(e); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'posts');

onRecordUpdateRequest((e) => {
  if (e.record.getString('form') !== e.record.original().getString('form') ||
      e.record.getString('type') !== e.record.original().getString('type')) {
    try { require(__hooks + '/lib/form-validation.js').checkPost(e); }
    catch (error) { throw new BadRequestError(String(error.message)); }
  }
  e.next();
}, 'posts');
