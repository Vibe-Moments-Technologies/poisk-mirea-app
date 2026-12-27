import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/glass_back_button.dart';
import '../../core/theme/app_theme.dart';
import '../../data/catalogs.dart';
import '../../data/content_type.dart';
import '../../data/models.dart';
import '../../data/interest_option.dart';
import '../../state/feed_filters.dart';
import '../../state/providers.dart';

class CatalogFiltersScreen extends ConsumerStatefulWidget {
  const CatalogFiltersScreen({
    super.key,
    required this.initial,
    required this.posts,
    required this.forms,
  });
  final FeedFilters initial;
  final List<Post> posts;
  final List<FormDefinition> forms;
  @override
  ConsumerState<CatalogFiltersScreen> createState() =>
      _CatalogFiltersScreenState();
}

class _CatalogFiltersScreenState extends ConsumerState<CatalogFiltersScreen> {
  late FeedFilters _draft = widget.initial;
  void _set(FeedFilters value) => setState(() => _draft = value);
  Set<String> _toggle(Set<String> values, String value, bool on) =>
      on ? {...values, value} : ({...values}..remove(value));
  @override
  Widget build(BuildContext context) {
    final types =
        ref.watch(contentTypesProvider).value ?? fallbackContentTypes();
    final interests =
        ref.watch(interestOptionsProvider).value ?? const <InterestOption>[];
    final orgs = {
      for (final p in widget.posts)
        if (p.organizationId.isNotEmpty)
          p.organizationId: p.organizationName ?? p.organizationId,
    };
    final count =
        applyFilters(
          widget.posts.where((p) => p.type != 'survey').toList(),
          _draft,
        ).length +
        widget.forms.where((f) => matchesSurveyFilters(f, _draft)).length;
    Widget section(String title, Widget child, {bool open = false}) => Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        collapsedShape: const RoundedRectangleBorder(side: BorderSide.none),
        title: Text(title),
        initiallyExpanded: open,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [child],
      ),
    );
    Widget choice(
      String label,
      String? current,
      Map<String, String> options,
      ValueChanged<String?> change,
    ) {
      final entries = {...options};
      if (current != null) entries.putIfAbsent(current, () => current);
      return DropdownButtonFormField<String>(
        key: ValueKey('$label:$current'),
        initialValue: current ?? '',
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: '', child: Text('Любой')),
          for (final e in entries.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => change(v == '' ? null : v),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const GlassBackButton(),
        title: const Text('Фильтры'),
        actions: [
          TextButton(
            onPressed: () => _set(FeedFilters(query: widget.initial.query)),
            child: const Text('Сбросить'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(_draft),
            child: Text(
              _draft.showArchived == widget.initial.showArchived
                  ? 'Показать: $count'
                  : 'Применить фильтры',
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          section(
            'Что ищем',
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in types)
                  FilterChip(
                    label: Text(type.title),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    selected: _draft.types.contains(type.code),
                    onSelected: (on) => _set(
                      _draft.copyWith(
                        types: _toggle(_draft.types, type.code, on),
                      ),
                    ),
                  ),
              ],
            ),
            open: true,
          ),
          section(
            'Где и как',
            Column(
              children: [
                choice(
                  'Формат',
                  _draft.format,
                  Catalogs.formats,
                  (v) => _set(_draft.copyWith(format: v)),
                ),
                const SizedBox(height: 16),
                choice('Кампус', _draft.campus, {
                  for (final c in Catalogs.campuses) c.id: c.title,
                }, (v) => _set(_draft.copyWith(campus: v))),
                const SizedBox(height: 16),
                choice('Институт', _draft.institute, {
                  if (ref.watch(onboardingCatalogProvider).value case final catalog?)
                    for (final i in catalog.institutes) i.code: i.short
                  else
                    for (final i in Catalogs.institutes) i.id: i.short,
                }, (v) => _set(_draft.copyWith(institute: v))),
                const SizedBox(height: 12),
                const Text(
                  'Эти условия относятся к публикациям. Опросы без таких данных не попадут в результаты.',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          section(
            'Организатор',
            Column(
              children: [
                choice(
                  'Источник',
                  _draft.source,
                  const {'university_dept': 'Вуз', 'partner': 'Партнёры'},
                  (v) => _set(_draft.copyWith(source: v, organizationId: null)),
                ),
                const SizedBox(height: 16),
                choice(
                  'Организация',
                  _draft.organizationId,
                  orgs,
                  (v) => _set(_draft.copyWith(organizationId: v)),
                ),
              ],
            ),
          ),
          section(
            'Интересы',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final group in groupInterests(interests).entries) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(group.key),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in group.value)
                        FilterChip(
                          label: Text(tag),
                          selected: _draft.tags.contains(tag),
                          onSelected: (on) => _set(
                            _draft.copyWith(
                              tags: _toggle(_draft.tags, tag, on),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          section(
            'Сроки и порядок',
            Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Архивные материалы'),
                  value: _draft.showArchived,
                  onChanged: (v) => _set(_draft.copyWith(showArchived: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Только предстоящие'),
                  value: _draft.onlyUpcoming,
                  onChanged: (v) => _set(_draft.copyWith(onlyUpcoming: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Сначала популярные'),
                  value: _draft.sortByPopularity,
                  onChanged: (v) => _set(_draft.copyWith(sortByPopularity: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
