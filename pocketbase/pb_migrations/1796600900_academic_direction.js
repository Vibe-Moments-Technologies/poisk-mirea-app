migrate(app => {
  const groups = app.findCollectionByNameOrId('academic_groups');
  groups.fields.add(new TextField({name:'direction', max:160}));
  app.save(groups);
}, app => {
  const groups = app.findCollectionByNameOrId('academic_groups');
  groups.fields.removeByName('direction');
  app.save(groups);
});
