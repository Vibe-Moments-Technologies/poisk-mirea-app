// Semantics are explicit. Anonymous surveys must never request profile fields.
onRecordCreateRequest((e) => {
  const validation = require(__hooks + '/lib/form-validation.js');
  try { validation.definition(e.record.getString('definition'), e.record.getString('kind')); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'forms');

onRecordUpdateRequest((e) => {
  const validation = require(__hooks + '/lib/form-validation.js');
  try { validation.definition(e.record.getString('definition'), e.record.getString('kind')); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'forms');

onRecordCreateRequest((e) => {
  let form;
  try { form = $app.findRecordById('forms', e.record.getString('form')); }
  catch (_) { throw new BadRequestError('Анкета не найдена.'); }
  if (!form.getBool('is_active')) throw new BadRequestError('Анкета недоступна.');
  const validation = require(__hooks + '/lib/form-validation.js');
  try { validation.answers(form.getString('definition'), form.getString('kind'), e.record.getString('answers')); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  if (form.getBool('one_response_per_device') && !e.record.getString('device_id')) {
    throw new BadRequestError('Не указан идентификатор устройства.');
  }
  e.next();
}, 'form_responses');
