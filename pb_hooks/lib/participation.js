const validation = require(__hooks + '/lib/form-validation.js');
const domains = {
  survey: ['surveys', 'survey_answers'],
  application: ['application_forms', 'applications'],
  registration: ['registration_forms', 'registrations'],
};
const invalid = message => { throw new BadRequestError(message); };
function validateForm(e) {
  const name = e.record.collection().name;
  const kind = e.record.getString('kind');
  try {
    if (domains[validation.purpose(kind,false)][0] !== name) throw Error('Тип формы не соответствует разделу.');
    if (e.record.original().getString('kind') && e.record.original().getString('kind') !== kind) {
      throw Error('Тип опубликованной формы нельзя изменить. Создайте новую.');
    }
    validation.definition(e.record.getString('definition'),kind);
  } catch (error) { invalid(String(error.message)); }
  if (kind === 'registration') e.record.set('one_response_per_device', true);
  e.next();
}

function submit(e, requested, data) {
  let reply;
  e.app.runInTransaction(app => {
    const id = String(data.form || '');
    const postId = String(data.post || '');
    const device = String(data.device_id || '');
    if (!device || device.length > 200) invalid('Не указан идентификатор устройства.');
    const index = app.findRecordById('forms', id);
    const purpose = validation.purpose(index.getString('kind'),index.getBool('instant_registration'));
    const [source, table] = domains[purpose];
    if (requested && requested !== table) invalid('Неверный раздел.');
    const form = app.findRecordById(source, id);
    if (!form.getBool('is_active')) invalid('Форма недоступна.');
    const now = Date.now();
    const expired = value => value && Date.parse(String(value).replace(' ','T')) <= now;
    if (form.getString('status') === 'closed' || expired(form.getString('end_date'))) invalid('Приём ответов завершён.');
    const post = postId ? app.findRecordById('posts',postId).publicExport() : null;
    if (post && (post.status !== 'published' || Date.parse(String(post.published_at).replace(' ','T')) > now ||
      expired(post.end_date))) invalid('Приём завершён.');
    try {
      validation.checkLink(form.publicExport(),post,validation.sectionOf(app,post));
      validation.answers(form.getString('definition'),form.getString('kind'),data.answers);
    } catch (err) { invalid(String(err.message)); }
    const registration = purpose === 'registration';
    const survey = purpose === 'survey';
    const row = new Record(app.findCollectionByNameOrId(table));
    row.set('form',id);
    // A standalone survey and its banner/post share the same one-answer limit.
    const scope = survey ? '' : postId;
    row.set('post',scope);
    row.set('answers',data.answers);
    if (registration || form.getBool('one_response_per_device')) {
      const key = $security.sha256(id+':'+scope+':'+device);
      const q = {form:id,post:scope,device_key:key};
      if (app.countRecords(table,$dbx.hashExp(q),...(registration?[$dbx.exp("state!='cancelled'")]:[]))) invalid('Вы уже отвечали на эту форму.');
      row.set('device_key', key);
    }
    reply = {purpose,registered:registration};
    if (!survey) {
      const receipt = $security.randomString(48);
      row.set('receipt',$security.sha256(receipt));
      row.set('state',registration?'confirmed':'pending');
      reply.receipt = receipt;
      reply.state = row.getString('state');
    }
    if (registration) {
      const limit = form.getInt('capacity');
      if (limit && app.countRecords(table,$dbx.hashExp({form:id,post:postId}),$dbx.exp("state!='cancelled'"))>=limit) invalid('Свободных мест нет.');
      if (post.issue_qr) {
        reply.ticket = $security.randomString(16);
        row.set('ticket',reply.ticket);
      }
    }
    app.save(row);
    reply.id = row.id;
  });
  return e.json(200,reply);
}

function changeState(e) {
  const action=e.request.pathValue('action');
  const data=e.requestInfo().body;
  const table=e.request.pathValue('table');
  if (table !== 'applications' && table !== 'registrations') invalid('Неверный раздел.');
  let reply;
  e.app.runInTransaction(app=>{
    const row=app.findRecordById(table,String(data.id||''));
    const registration=table==='registrations';
    const state=row.getString('state');
    const post=app.findRecordById('posts',row.getString('post'));
    if (action==='status'||action==='cancel') {
      if (!data.receipt || row.getString('receipt')!==$security.sha256(String(data.receipt))) throw new ForbiddenError();
      if (action==='cancel') {
        if (!registration || state!=='confirmed' || Date.parse(post.getString('end_date').replace(' ','T'))<=Date.now()) invalid('Отмена недоступна.');
        row.set('state','cancelled');
        app.save(row);
      }
    } else {
      const auth=e.auth;
      if (!auth || !app.canAccessRecord(row,e.requestInfo(),row.collection().viewRule) && !e.hasSuperuserAuth()) throw new ForbiddenError();
      if (action==='check-in' && registration) {
        if(state!=='confirmed' || !data.ticket || row.getString('ticket')!==data.ticket) invalid('Билет недействителен или уже использован.');
        row.set('state','attended');
      } else if (action==='review' && !registration) {
        if (!['approved','rejected','pending'].includes(data.state)) invalid('Выберите решение.');
        row.set('state',data.state);
        row.set('comment',String(data.comment||'').trim());
      } else invalid('Операция недоступна.');
      app.save(row);
    }
    reply={state:row.getString('state'),comment:registration?'':row.getString('comment')};
  });
  return e.json(200,reply);
}
module.exports={domains,submit,validateForm,changeState};
