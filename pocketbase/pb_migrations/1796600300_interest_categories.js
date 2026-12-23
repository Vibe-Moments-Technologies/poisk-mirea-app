migrate((app) => {
  const interests = app.findCollectionByNameOrId('interests');
  interests.fields.add(new TextField({name:'category', max:80}));
  app.save(interests);
}, () => { throw new Error('Restore the pre-migration backup to roll back interest categories.'); });
