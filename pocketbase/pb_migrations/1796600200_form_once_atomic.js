// Protect one-response forms from two concurrent requests from one device.
migrate((app) => {
  const responses = app.findCollectionByNameOrId('form_responses');
  responses.fields.add(new BoolField({name: 'once_enforced'}));
  responses.indexes.push('CREATE UNIQUE INDEX idx_form_response_once ON form_responses (form, device_id) WHERE once_enforced = 1');
  app.save(responses);
}, () => {
  throw new Error('Restore the pre-migration backup to roll back form_once_atomic.');
});
