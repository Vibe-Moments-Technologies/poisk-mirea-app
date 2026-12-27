migrate(app => {
  const posts = app.findCollectionByNameOrId('posts');
  posts.fields.add(new BoolField({name:'issue_qr'}));
  app.save(posts);
  app.db().newQuery('UPDATE posts SET issue_qr=1 WHERE form IN (SELECT id FROM registration_forms)').execute();
}, app => {
  const posts = app.findCollectionByNameOrId('posts');
  posts.fields.removeByName('issue_qr');
  app.save(posts);
});
