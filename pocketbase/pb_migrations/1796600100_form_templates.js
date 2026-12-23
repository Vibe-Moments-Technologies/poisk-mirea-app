migrate((app) => {
  const staff = '@request.auth.is_active = true && (@request.auth.role = "super_admin" || @request.auth.role = "administrator" || @request.auth.role = "moderator")';
  const owner = '@request.auth.is_active = true && owner = @request.auth.id';
  app.save(new Collection({name:'form_templates',type:'base',
    listRule:'(' + owner + ') || (' + staff + ')',
    viewRule:'(' + owner + ') || (' + staff + ')',
    createRule:'@request.auth.is_active = true && @request.body.owner = @request.auth.id',
    updateRule:'(' + owner + ') && @request.body.owner:changed = false',
    deleteRule:'(' + owner + ') || (' + staff + ')',
    fields:[
      {name:'title',type:'text',required:true,max:160},
      // Superusers are not users records, so keep the authenticated id as text.
      {name:'owner',type:'text',required:true,max:32},
      {name:'definition',type:'json',required:true,maxSize:200000},
    ],
  }));
}, () => { throw new Error('Restore backup to roll back templates without losing user data.'); });
