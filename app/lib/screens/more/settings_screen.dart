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
              ('Док', Icons.widgets_outlined, 'Кнопки и их порядок'),
              (
                'Оформление',
                Icons.palette_outlined,
                'Системная, светлая и тёмная тема',
              ),
              (
                'Данные и приватность',
                Icons.shield_outlined,
                'Что хранится и передаётся',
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
          if (section == 'Док') ...[
            const _GroupTitle('Док'),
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
          if (section == 'Данные и приватность') ...[
            const _GroupTitle('Данные и приватность'),
            SettingsGroup(
              children: const [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Text(
                    'Профиль и избранное остаются на устройстве. Если вы '
                    'отправляете анкету, введённые ответы передаются её автору. '
                    'Для обезличенных счётчиков приложение использует случайный '
                    'идентификатор устройства.',
                    style: AppText.footnote,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // Сброс локальных данных убран по просьбе владельца: студенту
            // незачем стирать профиль/избранное из приложения, а отладочные
            // сценарии решаются переустановкой. «О приложении» переехал
            // в «Ещё» — редкое действие не место в настройках.
            const SizedBox(height: 8),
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
    return SettingsGroup(
      children: [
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
        if (middle.length < 3)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final page in available)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: Text(page.label),
                    onPressed: () => save([...middle, page]),
                  ),
              ],
            ),
          ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'До пяти кнопок. Перетащите средние кнопки за ручку справа. Остальные страницы доступны в «Другом».',
            style: AppText.footnote,
          ),
        ),
      ],
    );
  }
}
