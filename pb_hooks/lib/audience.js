function validate(value) {
  if (value == null || value === '') return;
  const audience = typeof value === 'string' ? JSON.parse(value) : value;
  if (audience == null || Array.isArray(audience) && audience.length === 0) return;
  if (!audience || Array.isArray(audience) || typeof audience !== 'object') throw Error('Аудитория должна быть объектом.');
  const keys = ['groups', 'institutes', 'departments', 'levels', 'courses'];
  for (const key of Object.keys(audience)) {
    if (keys.indexOf(key) < 0) throw Error('Неизвестное условие аудитории.');
    const values = audience[key];
    if (!Array.isArray(values) || values.length > 200) throw Error('Некорректный список аудитории.');
    if (values.some(v => typeof v !== 'string' || !v.trim() || v.length > 160)) throw Error('Некорректное значение аудитории.');
    if (key === 'courses' && values.some(v => !/^[1-8]$/.test(v))) throw Error('Курс должен быть от 1 до 8.');
    if (key === 'groups' && values.some(v => !/^[А-ЯA-Z0-9-]{3,30}$/.test(v))) throw Error('Проверьте обозначения групп.');
  }
}
module.exports = {validate};
