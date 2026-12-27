/// Directory values are authoritative; a group name only supplies admission year.
class AcademicGroup {
  const AcademicGroup({required this.name, required this.institute,
    required this.department, this.direction, required this.level});
  final String name;
  final String institute;
  final String department;
  final String level;
  final String? direction;

  static final _pattern = RegExp(r'^([А-ЯA-Z0-9]+)-(\d{2})-(\d{2})$');
  static AcademicGroup? resolve(List<AcademicGroup> entries, String name) {
    final group = normalize(name);
    final code = _pattern.firstMatch(group)?.group(1);
    return entries.where((e) => e.name == code).firstOrNull ??
        entries.where((e) => e.name == group).firstOrNull;
  }

  static String normalize(String name) => name.trim().toUpperCase()
      .replaceAll(RegExp('[–—−]'), '-').replaceAll(RegExp(r'\s+'), '');

  factory AcademicGroup.fromJson(Map<String, dynamic> json) => AcademicGroup(
    name: normalize(json['name'] as String? ?? ''),
    direction: json['direction'] as String?,
    institute: (json['institute_code'] as String? ?? '').trim().toLowerCase(),
    department: json['department'] as String? ?? '',
    level: (json['level_code'] as String? ?? '').trim().toLowerCase(),
  );
}
