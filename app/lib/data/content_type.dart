import 'catalogs.dart';
import 'product_schema.dart';

class ContentType {
  const ContentType({required this.code, required this.title, required this.section,
    this.isActive = true, this.sortOrder = 0});
  final String code;
  final String title;
  final String section;
  final bool isActive;
  final int sortOrder;

  static ContentType? tryParse(dynamic value) {
    if (value is! Map) {
      return null;
    }
    final code = value['code'];
    final title = value['title'];
    final section = value['section'];
    if (code is! String || title is! String || section is! String ||
        code.isEmpty || title.isEmpty || !{'events', 'career', 'surveys'}.contains(section)) {
      return null;
    }
    return ContentType(code: code, title: title, section: section,
      isActive: value['is_active'] == true,
      sortOrder: (value['sort_order'] as num?)?.toInt() ?? 0);
  }
}

List<ContentType> fallbackContentTypes() => [
  for (final section in ['events', 'career', 'surveys'])
    for (final code in sectionTypes(section))
      ContentType(code: code, title: Catalogs.postTypeTitle(code), section: section),
];

Set<String> activeSectionTypes(List<ContentType> types, String section) =>
  types.where((type) => type.section == section && type.isActive)
    .map((type) => type.code).toSet();

/// Hidden types cannot be chosen for new publications, but existing posts
/// must stay visible in their original section.
Set<String> sectionContentTypes(List<ContentType> types, String section) =>
  types.where((type) => type.section == section).map((type) => type.code).toSet();

String contentTypeTitle(List<ContentType> types, String code) =>
  types.where((type) => type.code == code).map((type) => type.title)
    .firstOrNull ?? Catalogs.postTypeTitle(code);
