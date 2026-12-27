// Six independent collections. forms remains a read-only index for expand.form
// and clients installed before the split. Projection writes are transactional.
migrate(app => {
  const sql = s => app.db().newQuery(s).execute();
  const posts = app.findCollectionByNameOrId('posts');
  const staff = '@request.auth.is_active = true && (@request.auth.role = "super_admin" || @request.auth.role = "administrator" || @request.auth.role = "moderator")';
  const visible = 'is_active = true || (' + staff + ')';
  const manager = '@request.auth.is_active = true && (@request.auth.role = "super_admin" || @request.auth.role = "administrator")';
  const participantAccess = '('+staff+') || (@request.auth.is_active = true && @request.auth.organization != "" && post.organization = @request.auth.organization && (@request.auth.role = "org_admin" || (@request.auth.role = "org_member" && post.author = @request.auth.id)))';
  const index = app.findCollectionByNameOrId('forms');
  index.listRule = index.viewRule = visible;
  index.createRule = index.updateRule = index.deleteRule = null;
  app.save(index);
  const old = app.findCollectionByNameOrId('form_responses');
  old.listRule = old.viewRule = old.updateRule = old.deleteRule = null;
  app.save(old);
  const text = (name,max) => ({name,type:'text',max});
  const select = (name,values) => ({name,type:'select',values,required:true,maxSelect:1});
  const relation = (name,collection,required) => ({name,type:'relation',collectionId:collection.id,required,maxSelect:1,cascadeDelete:false});
  for (const [source,results,kind] of [
    ['surveys','survey_answers','survey'],
    ['application_forms','applications','application'],
    ['registration_forms','registrations','registration'],
  ]) {
    const poll = kind === 'survey', ticket = kind === 'registration';
    const forms = new Collection({
      name:source,type:'base',listRule:visible,viewRule:visible,createRule:staff,updateRule:staff,deleteRule:manager,
      fields:[
        {...text('title',240),required:true}, {name:'definition',type:'json',required:true,maxSize:500000},
        text('success_text',4000),text('form_id',32),{name:'is_active',type:'bool'},
        {name:'one_response_per_device',type:'bool'},select('kind',poll?['survey','anon_survey']:[kind]),
        text('author_name',160),{name:'end_date',type:'date'},text('result_text',8000),
        {name:'status',type:'select',values:['active','closed'],maxSelect:1},
        ...(poll?[{name:'image',type:'file',maxSelect:1,maxSize:2097152,mimeTypes:['image/jpeg','image/png','image/webp']}]:[]),
        ...(ticket?[{name:'capacity',type:'number',onlyInt:true,min:0,max:1000000}]:[]),
      ],
    });
    app.save(forms);
    const read=poll?staff:participantAccess;
    const entries = new Collection({
      name:results,type:'base',listRule:read,viewRule:read,
      // Only the validated participation endpoints may insert or transition records.
      createRule:null,updateRule:null,deleteRule:null,
      fields:[
        relation('form',forms,true),relation('post',posts,!poll),
        // An all-optional form can submit {}. The hook enforces mandatory questions.
        {name:'answers',type:'json',maxSize:500000},
        {...text('device_key',128),hidden:true},{name:'created',type:'autodate',onCreate:true},
        ...(poll?[]:[{...text('receipt',128),hidden:true},
          select('state',ticket?['confirmed','cancelled','attended']:['pending','approved','rejected']),
          ticket?text('ticket',32):text('comment',1000)]),
      ],
      indexes:[
        'CREATE INDEX idx_'+results+'_form ON '+results+' (form,post)',
        "CREATE UNIQUE INDEX uq_"+results+"_once ON "+results+" (form,post,device_key) WHERE device_key != ''"+(ticket?" AND state != 'cancelled'":""),
        ...(ticket?["CREATE UNIQUE INDEX uq_entry_ticket ON registrations(ticket) WHERE ticket != ''"]:[]),
      ],
    });
    app.save(entries);
    const cols = 'id,title,definition,success_text,is_active,one_response_per_device,form_id,author_name,end_date,status,result_text'+(poll?',image':'');
    const filter = poll?"kind IN ('survey','anon_survey')":"kind='application' AND instant_registration="+(ticket?1:0);
    sql('INSERT INTO '+source+' ('+cols+',kind) SELECT '+cols+','+(ticket?"'registration'":"kind")+' FROM forms WHERE '+filter);
    const projection = cols.split(',').map(k=>'NEW.'+k).join(',')+','+(ticket?"'application'":"NEW.kind")+','+(ticket?1:0);
    const keys = cols+',kind,instant_registration';
    sql('CREATE TRIGGER '+source+'_insert AFTER INSERT ON '+source+' BEGIN INSERT INTO forms ('+keys+') VALUES ('+projection+'); END');
    sql('CREATE TRIGGER '+source+'_update AFTER UPDATE ON '+source+' BEGIN UPDATE forms SET ('+keys+')=('+projection+') WHERE id=OLD.id; END');
    sql('CREATE TRIGGER '+source+'_delete BEFORE DELETE ON '+source+' BEGIN '+
      "SELECT RAISE(ABORT,'Form in use') WHERE EXISTS (SELECT 1 FROM posts WHERE form=OLD.id) OR EXISTS (SELECT 1 FROM "+results+" WHERE form=OLD.id); DELETE FROM forms WHERE id=OLD.id; END");
    const rows=app.findRecordsByFilter('form_responses','', '',0,0);
    for(const row of rows) {
      const id=row.getString('form');
      if(!app.countRecords(source,$dbx.hashExp({id:id}))) continue;
      const r=new Record(entries);
      r.id=row.id;
      for(const field of ['form','post','answers']) r.set(field,row.get(field));
      const post=poll?'':row.getString('post');
      r.set('post',post);
      if(!poll) {
        if(!post) throw Error('Missing publication for '+row.id);
        r.set('state',ticket?'confirmed':'pending');
        if(ticket) r.set('ticket',$security.randomString(16));
      }
      if(ticket || row.getBool('once_enforced')) r.set('device_key',$security.sha256(id+':'+post+':'+row.getString('device_id')));
      app.save(r);
      if(row.getString('created')) app.db().newQuery("UPDATE "+results+" SET created={:created} WHERE id={:id}").bind({created:row.getString('created'),id:r.id}).execute();
      app.delete(row);
    }
  }
  if(app.countRecords('form_responses')!==0) throw Error('Unclassified legacy responses');
  // Seat limits must also survive parallel requests for the last place.
  sql("CREATE TRIGGER seat_limit BEFORE INSERT ON registrations WHEN NEW.state!='cancelled' AND (SELECT capacity FROM registration_forms WHERE id=NEW.form)>0 AND (SELECT count(*) FROM registrations WHERE form=NEW.form AND post=NEW.post AND state!='cancelled') >= (SELECT capacity FROM registration_forms WHERE id=NEW.form) BEGIN SELECT RAISE(ABORT,'No seats'); END");
  sql("CREATE TRIGGER capacity_floor BEFORE UPDATE OF capacity ON registration_forms WHEN NEW.capacity>0 AND EXISTS (SELECT 1 FROM registrations WHERE form=NEW.id AND state!='cancelled' GROUP BY post HAVING count(*)>NEW.capacity) BEGIN SELECT RAISE(ABORT,'Below existing registrations'); END");
},()=>{throw Error('Restore the pre-split backup to preserve participation records.');});
