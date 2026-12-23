onRecordCreateRequest((e) => {
  const formId = e.record.getString('form');
  const deviceId = e.record.getString('device_id');
  let form;
  try { form = e.app.findRecordById('forms', formId); }
  catch (_) { throw new BadRequestError('Анкета не найдена.'); }
  if (form.getString('status') === 'closed') throw new BadRequestError('Опрос завершён — отвечать больше нельзя.');
  const end = form.getString('end_date');
  if (end && Date.parse(end) < Date.now()) throw new BadRequestError('Опрос завершён — отвечать больше нельзя.');
  const once = form.getBool('one_response_per_device');
  e.record.set('once_enforced', once);
  if (once) {
    if (!deviceId) throw new BadRequestError('Не указан идентификатор устройства.');
    const counter = new DynamicModel({n: 0});
    e.app.db().newQuery('SELECT COUNT(*) AS n FROM form_responses WHERE form = {:f} AND device_id = {:d}')
      .bind({f: formId, d: deviceId}).one(counter);
    if (counter.n > 0) throw new BadRequestError('Вы уже отвечали на эту анкету.');
  }
  e.next();
}, 'form_responses');
