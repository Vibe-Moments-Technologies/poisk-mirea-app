import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_scroll.dart';
import '../../core/widgets/glass_back_button.dart';
import '../../core/widgets/settings_list.dart';
import '../../state/providers.dart';
import '../../state/navigation_state.dart';

/// Настройки: оформление, данные, вход в «О приложении».
///
/// Отдельный экран (раньше всё лежало в «Ещё» вперемешку с профилем):
/// так «Ещё» остаётся коротким списком, а редкие действия не мозолят глаза.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.section});
  final String? section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    return Scaffold(
      appBar: AppBar(
        title: ScreenTitle(section ?? 'Настройки'),
        centerTitle: false,
        leading: const GlassBackButton(),
      ),
      body: ListView(
        physics: AppScroll.plain,
        padding: EdgeInsets.fromLTRB(
          pad,
          8,
          pad,
          AppInsets.screenBottom(context),
        ),
        children: [
          if (section == null) ...[
            for (final item in const [
              ('Нижняя панель', Icons.widgets_outlined, 'Кнопки и их порядок'),
              (
                'Оформление',
                Icons.palette_outlined,
                'Системная, светлая и тёмная тема',
              ),
            ])
              ListTile(
                leading: Icon(item.$2),
                title: Text(item.$1),
                subtitle: Text(item.$3),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context)
                    .push(appRoute(context, SettingsScreen(section: item.$1))),
              ),
          ],
          if (section == 'Нижняя панель') ...[
            const _DockEditor(),
            const SizedBox(height: 24),
          ],
          if (section == 'Оформление') ...[
            const _GroupTitle('Оформление'),
            // RadioGroup управляет выбором на уровне группы: сами плитки
            // в новом Flutter не принимают groupValue/onChanged.
            RadioGroup<ThemeMode>(
              groupValue: themeMode,
              onChanged: (v) {
                if (v != null) ref.read(themeModeProvider.notifier).set(v);
              },
              child: const SettingsGroup(
                children: [
                  _ThemeTile(ThemeMode.system, 'Как в системе'),
                  _ThemeTile(ThemeMode.light, 'Светлая'),
                  _ThemeTile(ThemeMode.dark, 'Тёмная'),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile(this.mode, this.label);
  final ThemeMode mode;
  final String label;

  @override
  Widget build(BuildContext context) => RadioListTile<ThemeMode>(
    value: mode,
    title: Text(label, style: AppText.headline),
  );
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: AppText.section.copyWith(color: AppColors.secondaryLight),
    ),
  );
}

class _DockEditor extends ConsumerWidget {
  const _DockEditor();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages = ref.watch(dockProvider);
    final middle = pages.where((p) => !p.fixed).toList();
    final available = AppPage.values
        .where((p) => !p.fixed && !pages.contains(p))
        .toList();
    void save(List<AppPage> value) =>
        ref.read(dockProvider.notifier).save(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ваши быстрые страницы', style: AppText.headline),
        const SizedBox(height: 8),
        const Text(
          'Добавьте до трёх страниц между «Лентой» и «Другим». Перетащите их за ручку справа, чтобы изменить порядок.',
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              for (final page in pages)
                Expanded(
                  child: Column(
                    children: [
                      Icon(page.icon, size: 22),
                      const SizedBox(height: 6),
                      Text(
                        page.dockLabel,
                        style: AppText.caption,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('В нижней панели', style: AppText.headline),
        const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('Лента'),
          subtitle: Text('Всегда первая'),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: middle.length,
          onReorderItem: (oldIndex, newIndex) {
            final next = [...middle];
            next.insert(newIndex, next.removeAt(oldIndex));
            save(next);
          },
          itemBuilder: (_, i) => ListTile(
            key: ValueKey(middle[i]),
            leading: Icon(middle[i].icon),
            title: Text(middle[i].label),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Убрать ${middle[i].label}',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => save([...middle]..removeAt(i)),
                ),
                Semantics(
                  label: 'Порядок: ${middle[i].label}',
                  onIncrease: i < middle.length - 1
                      ? () {
                          final next = [...middle];
                          next.insert(i + 1, next.removeAt(i));
                          save(next);
                        }
                      : null,
                  onDecrease: i > 0
                      ? () {
                          final next = [...middle];
                          next.insert(i - 1, next.removeAt(i));
                          save(next);
                        }
                      : null,
                  child: ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(
                        Icons.drag_handle,
                        semanticLabel: 'Перетащить',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('Другое'),
          subtitle: Text('Всегда последняя'),
        ),
        const SizedBox(height: 24),
        const Text('Другие страницы', style: AppText.headline),
        const Text('Убранные страницы остаются в разделе «Другое».'),
        for (final page in available)
          ListTile(
            leading: Icon(page.icon),
            title: Text(page.label),
            trailing: IconButton(
              tooltip: 'Добавить ${page.label}',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: middle.length < 3
                  ? () => save([...middle, page])
                  : null,
            ),
          ),
        if (middle.length == 3)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Панель заполнена. Уберите одну страницу, чтобы добавить другую.',
            ),
          ),
      ],
    );
  }
}
