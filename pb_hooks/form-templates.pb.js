onRecordCreateRequest((e) => {
  const validation = require(__hooks + '/lib/form-validation.js');
  try { validation.definition(e.record.getString('definition'), 'application'); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'form_templates');
onRecordUpdateRequest((e) => {
  const validation = require(__hooks + '/lib/form-validation.js');
  try { validation.definition(e.record.getString('definition'), 'application'); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'form_templates');
