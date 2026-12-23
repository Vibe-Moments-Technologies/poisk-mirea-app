onRecordCreateRequest((e) => {
  try { require(__hooks + '/lib/audience.js').validate(e.record.getString('audience')); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'posts');
onRecordUpdateRequest((e) => {
  try { require(__hooks + '/lib/audience.js').validate(e.record.getString('audience')); }
  catch (error) { throw new BadRequestError(String(error.message)); }
  e.next();
}, 'posts');
