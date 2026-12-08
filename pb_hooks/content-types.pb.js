onRecordCreateRequest((e) => { require(__hooks + '/lib/content-types.js').prepare(e, true); e.next(); }, 'content_types');
onRecordUpdateRequest((e) => { require(__hooks + '/lib/content-types.js').prepare(e, false); e.next(); }, 'content_types');
