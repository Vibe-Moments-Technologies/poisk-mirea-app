// A content type's code and section are permanent once created. Titles,
// visibility and order may change without reclassifying existing posts.
function prepare(e, creating) {
  const code = e.record.getString('code');
  const section = e.record.getString('section');
  if (!/^[a-z_]{2,40}$/.test(code) || ['events', 'career', 'surveys'].indexOf(section) < 0) {
    throw new BadRequestError('Укажите корректный код и раздел типа.');
  }
  if (!creating) {
    const old = e.app.findRecordById('content_types', e.record.id);
    if (old.getString('code') !== code || old.getString('section') !== section) {
      throw new BadRequestError('Код и раздел существующего типа менять нельзя.');
    }
    return;
  }
  const posts = e.app.findCollectionByNameOrId('posts');
  const field = posts.fields.getByName('type');
  if (field.values.indexOf(code) < 0) {
    field.values = field.values.concat([code]);
    e.app.save(posts);
  }
}
module.exports = {prepare};
