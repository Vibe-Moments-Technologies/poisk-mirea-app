// Temporary academic mappings for exercising profile autofill and recommendations.
// Replace these records with verified university data before a public release.
migrate((app) => {
  const groups = app.findCollectionByNameOrId('academic_groups');
  for (const [name, department] of [
    ['БИСО-02-23', 'Тестовая кафедра ИКБ'],
    ['DEMO-01-24', 'Тестовая кафедра ИКБ'],
    ['DEMO-02-25', 'Тестовая кафедра ИКБ'],
  ]) {
    const row = new Record(groups);
    row.set('name', name);
    row.set('institute_code', 'ikb');
    row.set('department', department);
    row.set('level_code', 'bachelor');
    row.set('is_active', true);
    app.save(row);
  }
}, () => {
  throw new Error('Restore the pre-migration backup to roll back test academic groups.');
});
