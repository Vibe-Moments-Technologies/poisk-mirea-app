// Keep the shared questionnaire format and record IDs used by existing clients.
migrate((app) => {
  const forms = app.findCollectionByNameOrId('forms');
  forms.fields.add(new BoolField({name: 'instant_registration'}));
  app.save(forms);
  const responses = app.findCollectionByNameOrId('form_responses');
  responses.fields.add(new TextField({name: 'purpose', max: 16}));
  responses.fields.add(new BoolField({name: 'registered'}));
  responses.indexes.push('CREATE INDEX idx_response_purpose ON form_responses (purpose, form)');
  app.save(responses);
  app.db().newQuery("UPDATE forms SET kind='application' WHERE kind IS NULL OR kind=''").execute();
  app.db().newQuery("UPDATE form_responses SET purpose=CASE WHEN form IN (SELECT id FROM forms WHERE kind IN ('survey','anon_survey')) THEN 'survey' WHEN form IN (SELECT id FROM forms WHERE kind='application') THEN 'application' ELSE 'unknown' END").execute();
}, () => {
  throw new Error('Restore the pre-migration backup to roll back form_purposes.');
});
