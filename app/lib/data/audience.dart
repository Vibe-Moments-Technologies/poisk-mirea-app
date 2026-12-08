import 'local_store.dart';

/// OR within a dimension; AND across dimensions. Unknown profile is not excluded.
bool matchesAudience(Map<String, dynamic> audience, StudentProfile profile) {
  final values = <String, String?>{
    'groups': profile.group?.toUpperCase(), 'institutes': profile.institute,
    'departments': profile.department, 'levels': profile.level,
    'courses': profile.course?.toString(),
  };
  for (final entry in values.entries) {
    final allowed = audience[entry.key];
    if (allowed is! List || allowed.isEmpty || entry.value == null) continue;
    if (!allowed.map((v) => v.toString()).contains(entry.value)) return false;
  }
  return true;
}
