const assert = require('node:assert/strict');
const policy = require('../pb_hooks/lib/access.js');
const forms = require('../pb_hooks/lib/form-validation.js');
const member = {id:'member', role:'org_member', organization:'org-a', is_active:true};
const admin = {...member, id:'admin', role:'org_admin'};
const moderator = {...member, id:'mod', role:'moderator', organization:''};
const user = {...member, can_publish:false};
const draft = {id:'post', author:'member', organization:'org-a', status:'draft'};
assert.throws(() => policy.userWrite(member, user, {...user, can_publish:true}));
assert.throws(() => policy.userWrite({...admin, is_active:false}, user, user));
assert.throws(() => policy.userWrite(admin, user, {...user, organization:'org-b'}));
assert.throws(() => policy.userWrite(admin, {...user, organization:'org-b'}, user));
assert.throws(() => policy.userWrite(admin, user, {...user, role:'org_admin'}));
assert.doesNotThrow(() => policy.userWrite(admin, user, {...user, is_active:false}));
assert.doesNotThrow(() => policy.userWrite(member, user, {...user, name:'Name'}));
assert.throws(() => policy.postWrite(member, draft, {...draft, organization:'org-b'}));
assert.throws(() => policy.postWrite(member, draft, {...draft, author:'admin'}));
assert.throws(() => policy.postWrite(member, draft, {...draft, status:'published'}));
assert.throws(() => policy.postWrite(admin, {...draft, status:'published'}, {...draft, status:'published', title:'Changed'}));
assert.doesNotThrow(() => policy.postWrite(member, draft, {...draft, status:'pending_review'}));
assert.doesNotThrow(() => policy.postWrite(moderator, {...draft, status:'pending_review'}, {...draft, status:'published'}));
assert.throws(() => policy.postWrite(moderator, draft, {...draft, status:'rejected'}));
const definition = {steps:[{id:'name-1', isMandatory:true, answerFormat:{type:'text', profileField:'fio', maxLength:100}}]};
assert.throws(() => forms.definition(definition, 'anon_survey'));
assert.throws(() => forms.answers(definition, 'survey', {}));
assert.throws(() => forms.answers(definition, 'survey', {'name-1':true}));
assert.throws(() => forms.answers(definition, 'survey', {'name-1':'Name', hidden:'injected'}));
assert.doesNotThrow(() => forms.answers(definition, 'survey', {'name-1':'Name'}));
assert.throws(() => forms.definition({steps:[definition.steps[0],definition.steps[0]]}, 'survey'));
assert.throws(() => forms.definition({steps:[{id:'bad', answerFormat:{type:'unknown'}}]}, 'survey'));
assert.throws(() => forms.definition({steps:[{id:'bad', answerFormat:{type:'text', profileField:'birth_date'}}]}, 'survey'));
assert.throws(() => forms.answers({steps:[{id:'s', isMandatory:true, answerFormat:{type:'student', fields:['fio','group']}}]}, 'survey', {s:{fio:'Name'}}));
const audience = require('../pb_hooks/lib/audience.js');
assert.doesNotThrow(() => audience.validate({groups:['БИСО-02-23'],courses:['4']}));
assert.throws(() => audience.validate({unknown:['value']}));
assert.throws(() => audience.validate({groups:'БИСО-02-23'}));
assert.throws(() => audience.validate({courses:['99']}));
assert.throws(() => audience.validate({groups:['a" || true']}));
assert.throws(() => audience.validate({institutes:[null]}));

const survey = {id:'poll',kind:'survey'};
const signup = {id:'signup',kind:'application',instant_registration:true};
const event = {form:'signup',type:'event'};
assert.equal(forms.checkLink(survey,null),'survey');
assert.equal(forms.checkLink(signup,event,'events'),'application');
assert.equal(forms.checkLink({...signup,kind:'',instant_registration:false},event),'application');
assert.throws(()=>forms.checkLink(signup,null));
assert.throws(()=>forms.checkLink(survey,{...event,form:'poll'}));
assert.throws(()=>forms.checkLink(signup,{...event,form:'other'},'events'));
assert.throws(()=>forms.checkLink(signup,{...event,type:'internship'},'career'));
assert.throws(()=>forms.purpose('anon_survey',true));
assert.throws(()=>forms.purpose('invalid',false));
assert.equal(forms.checkLink(survey,{form:'poll',type:'custom_poll'},'surveys'),'survey');
assert.throws(()=>forms.checkLink(signup,{...event,type:'custom_job'},'career'));

// The create hook must derive both fields even if a stale client supplied values.
let submit;
require('node:vm').runInNewContext(require('node:fs').readFileSync(require.resolve('../pb_hooks/form-validation.pb.js'),'utf8'), {
  __hooks:'', require:()=>forms, BadRequestError:Error,
  onRecordUpdateRequest:()=>{},
  onRecordCreateRequest:(fn,name)=>{if(name==='form_responses') submit=fn;}
});
function response(form, post) {
  function record(data) {
    return {
      getString:key=>data[key]||'', getBool:key=>!!data[key],
      set:(key,value)=>{data[key]=value;}, publicExport:()=>data
    };
  }
  const data = {form:form.id, post:post?'p':'', answers:'{}', registered:true, purpose:'application'};
  const app = {
    findRecordById:name=>name==='forms'?record({...form,definition:'{"steps":[]}',is_active:true}):record(post),
    findFirstRecordByFilter:()=>record({section:'events'})
  };
  let saved=false;
  submit({app,record:record(data),next:()=>{saved=true;}});
  assert.ok(saved);
  return [data.purpose,data.registered];
}
const published = {...event,status:'published'};
assert.deepEqual(response(survey,null), ['survey',false]);
assert.deepEqual(response(signup,published), ['application',true]);
assert.deepEqual(response({...signup,instant_registration:false},published), ['application',false]);
assert.throws(()=>response(signup,{...published,status:'draft'}));
assert.throws(()=>response(signup,{...published,end_date:'2020-01-01'}));

// Exercise the migration SQL on disposable data without loading a real PB directory.
const {DatabaseSync} = require('node:sqlite');
const db = new DatabaseSync(':memory:');
db.exec(`CREATE TABLE forms (id TEXT PRIMARY KEY, kind TEXT);
  CREATE TABLE form_responses (form TEXT, answers TEXT);
  INSERT INTO forms VALUES ('poll','survey'),('anon','anon_survey'),('job',''),('registration','application');
  INSERT INTO form_responses VALUES ('poll','1'),('anon','2'),('job','3'),('registration','4'),('missing','5');`);
const migration = require.resolve('../pocketbase/pb_migrations/1796600600_form_purposes.js');
const field = class {constructor({name}) {this.name = name;}};
require('node:vm').runInNewContext(require('node:fs').readFileSync(migration,'utf8'), {
  BoolField: field, TextField: field,
  migrate: up => up({
    findCollectionByNameOrId: table => ({
      indexes: [],
      fields: {add: f => db.exec('ALTER TABLE '+table+' ADD COLUMN '+f.name+' '+(f.name==='purpose'?'TEXT':'INTEGER DEFAULT 0'))}
    }),
    save: collection => collection.indexes.forEach(sql=>db.exec(sql)),
    db: () => ({newQuery: sql => ({execute: () => db.exec(sql)})})
  })
});
assert.equal(db.prepare("SELECT kind FROM forms WHERE id='job'").get().kind, 'application');
assert.deepEqual(db.prepare('SELECT * FROM form_responses ORDER BY answers').all().map(row=>[row.answers,row.purpose,row.registered]), [
  ['1','survey',0],['2','survey',0],['3','application',0],['4','application',0],['5','unknown',0]
]);
db.close();
console.log('Product access, form purpose, migration and audience checks passed');
