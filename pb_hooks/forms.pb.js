routerAdd('GET','/api/forms/responses-count/{formId}',e=>{
  const id=e.request.pathValue('formId');
  const form=e.app.findRecordById('forms',id);
  if (!form.getBool('is_active')) return e.json(200,{count:0});
  const kind=require(__hooks+'/lib/form-validation.js').purpose(form.getString('kind'),form.getBool('instant_registration'));
  const table=require(__hooks+'/lib/participation.js').domains[kind][1];
  const where={form:id};
  const post=e.request.url.query().get('post');
  if(post && kind!=='survey') where.post=post;
  if(kind!=='registration') return e.json(200,{count:e.app.countRecords(table,$dbx.hashExp(where))});
  const capacity=e.app.findRecordById('registration_forms',id).getInt('capacity');
  return e.json(200,{count:e.app.countRecords(table,$dbx.hashExp(where),$dbx.exp("state!='cancelled'")),capacity});
});
