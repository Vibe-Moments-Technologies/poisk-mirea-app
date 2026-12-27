onRecordCreateRequest(e => require(__hooks+'/lib/participation.js').validateForm(e), 'surveys','application_forms','registration_forms');
onRecordUpdateRequest(e => require(__hooks+'/lib/participation.js').validateForm(e), 'surveys','application_forms','registration_forms');

routerAdd('POST','/api/participation/{table}',e =>
  require(__hooks+'/lib/participation.js').submit(e,e.request.pathValue('table'),e.requestInfo().body));
routerAdd('POST','/api/participation/{table}/{action}',e =>
  require(__hooks+'/lib/participation.js').changeState(e));

// Old clients still post here, but no new records go into the legacy table.
onRecordCreateRequest(e => require(__hooks+'/lib/participation.js').submit(e,'',{
  form:e.record.getString('form'),post:e.record.getString('post'),
  answers:JSON.parse(e.record.getString('answers')||'null'),device_id:e.record.getString('device_id'),
}),'form_responses');

onRecordCreateRequest(e => {
  try { require(__hooks + '/lib/form-validation.js').checkPost(e); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'posts');
onRecordUpdateRequest(e => {
  if (e.record.getString('form') !== e.record.original().getString('form') ||
      e.record.getString('type') !== e.record.original().getString('type')) {
    try { require(__hooks + '/lib/form-validation.js').checkPost(e); }
    catch (error) { throw new BadRequestError(String(error.message)); }
  }
  e.next();
}, 'posts');
