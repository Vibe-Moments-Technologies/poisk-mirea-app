/// Directory values are authoritative; a group name only supplies admission year.
class AcademicGroup {
  const AcademicGroup({required this.name, required this.institute,
    required this.department, required this.level});
  final String name;
  final String institute;
  final String department;
  final String level;

  static String normalize(String name) => name.trim().toUpperCase()
      .replaceAll(RegExp('[–—−]'), '-').replaceAll(RegExp(r'\s+'), '');

  factory AcademicGroup.fromJson(Map<String, dynamic> json) => AcademicGroup(
    name: json['name'] as String? ?? '',
    institute: (json['institute_code'] as String? ?? '').trim().toLowerCase(),
    department: json['department'] as String? ?? '',
    level: (json['level_code'] as String? ?? '').trim().toLowerCase(),
  );
}
