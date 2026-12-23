// Additive migration for PocketBase 0.28+. Back up pb_data before deployment.
migrate((app) => {
  const staff = '@request.auth.is_active = true && (@request.auth.role = "super_admin" || @request.auth.role = "administrator" || @request.auth.role = "moderator")';
  const managers = '@request.auth.is_active = true && (@request.auth.role = "super_admin" || @request.auth.role = "administrator")';
  app.save(new Collection({name: 'academic_groups', type: 'base',
    listRule: 'is_active = true || (' + staff + ')', viewRule: 'is_active = true || (' + staff + ')',
    createRule: managers, updateRule: managers, deleteRule: managers,
    fields: [
      {name: 'name', type: 'text', required: true, max: 30, pattern: '^[А-ЯA-Z0-9-]+$'},
      {name: 'institute_code', type: 'text', required: true, max: 80},
      {name: 'department', type: 'text', required: true, max: 160},
      {name: 'level_code', type: 'text', required: true, max: 80},
      {name: 'is_active', type: 'bool'},
    ], indexes: ['CREATE UNIQUE INDEX idx_academic_group_name ON academic_groups (name)'],
  }));
  app.save(new Collection({name: 'content_types', type: 'base',
    listRule: '', viewRule: '', createRule: managers, updateRule: managers, deleteRule: managers,
    fields: [
      {name: 'code', type: 'text', required: true, max: 40, pattern: '^[a-z_]+$'},
      {name: 'title', type: 'text', required: true, max: 80},
      {name: 'section', type: 'select', required: true, values: ['events', 'career', 'surveys'], maxSelect: 1},
      {name: 'is_active', type: 'bool'},
      {name: 'sort_order', type: 'number'},
    ], indexes: ['CREATE UNIQUE INDEX idx_content_type_code ON content_types (code)'],
  }));
  const types = app.findCollectionByNameOrId('content_types');
  [['event', 'Мероприятие', 'events'], ['project', 'Проект', 'events'], ['scholarship', 'Стипендия', 'events'],
    ['internship', 'Стажировка', 'career'], ['vacancy', 'Вакансия', 'career'], ['survey', 'Опрос', 'surveys']].forEach((t, i) => {
    const row = new Record(types);
    row.set('code', t[0]); row.set('title', t[1]); row.set('section', t[2]); row.set('is_active', true); row.set('sort_order', i);
    app.save(row);
  });
  const posts = app.findCollectionByNameOrId('posts');
  // The existing post type is a PocketBase select. Keep its values in sync
  // with the editable directory; existing records retain their field and data.
  const postType = posts.fields.getByName('type');
  postType.values = Array.from(new Set([...(postType.values || []),
    'event', 'project', 'scholarship', 'internship', 'vacancy', 'survey']));
  posts.fields.add(new JSONField({name: 'audience', maxSize: 20000}));
  const ownPosts = '@request.auth.is_active = true && @request.auth.organization != "" && organization = @request.auth.organization && (@request.auth.role = "org_admin" || (@request.auth.role = "org_member" && author = @request.auth.id))';
  posts.listRule = '(status = "published" && published_at <= @now) || (' + staff + ') || (' + ownPosts + ')';
  posts.viewRule = posts.listRule;
  posts.createRule = '@request.auth.is_active = true';
  posts.updateRule = '(' + staff + ') || (' + ownPosts + ')';
  posts.deleteRule = '(' + managers + ') || (' + ownPosts + ' && @request.auth.role = "org_admin" && status != "published")';
  app.save(posts);
  const users = app.findCollectionByNameOrId('users');
  const team = '@request.auth.is_active = true && @request.auth.role = "org_admin" && @request.auth.organization != "" && organization = @request.auth.organization && role = "org_member"';
  users.listRule = '(' + managers + ') || (' + team + ') || (id = @request.auth.id && @request.auth.is_active = true)';
  users.viewRule = users.listRule;
  users.createRule = '(' + managers + ') || (@request.auth.role = "org_admin" && @request.auth.is_active = true && @request.auth.organization != "")';
  users.updateRule = users.listRule;
  users.deleteRule = '(' + managers + ') || (' + team + ')';
  app.save(users);
}, () => {
  // Reverting rights or dropping directories can expose data or destroy mappings.
  throw new Error('Restore the pre-migration backup to roll back product_v2.');
});
