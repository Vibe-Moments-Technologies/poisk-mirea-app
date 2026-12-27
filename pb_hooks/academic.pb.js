routerAdd('POST','/api/academic/import',e=>{
  const auth=e.auth;
  if (!e.hasSuperuserAuth() && !(auth && auth.collection().name==='users' &&
    auth.getBool('is_active') && ['administrator','super_admin'].includes(auth.getString('role')))) throw new ForbiddenError();
  const rows=e.requestInfo().body.rows;
  if(!Array.isArray(rows) || !rows.length || rows.length>1000) throw new BadRequestError('Нужно от 1 до 1000 строк.');
  e.app.runInTransaction(app=>{
    const groups=app.findCollectionByNameOrId('academic_groups');
    const codes=table=>app.findAllRecords(table).map(r=>r.getString('code').toLowerCase());
    const institutes=codes('institutes'),levels=codes('levels');
    const seen=new Set();
    rows.forEach((v,i)=>{
      if(!v || !/^[А-ЯA-Z0-9]{1,30}$/.test(v.name || '') || seen.has(v.name) ||
        !institutes.includes(v.institute_code) || !levels.includes(v.level_code) ||
        ![v.direction,v.department].every(s=>typeof s==='string' && s.trim() && s.length<=160))
        throw new BadRequestError('Проверьте строку '+(i+2));
      seen.add(v.name);
      const old=app.findRecordsByFilter('academic_groups','name={:name}','',1,0,{name:v.name})[0];
      const record=old || new Record(groups);
      for(const field of ['name','institute_code','department','direction','level_code']) record.set(field,v[field]);
      if(!old) record.set('is_active',true);
      app.save(record);
    });
  });
  return e.json(200,{count:rows.length});
});
