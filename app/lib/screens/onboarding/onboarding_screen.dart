import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/group_field.dart';
import '../../data/local_store.dart';
import '../../data/interest_option.dart';
import '../../data/catalogs.dart';
import '../../state/providers.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.initial,
    required this.onDone,
  });
  final StudentProfile initial;
  final ValueChanged<StudentProfile> onDone;
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  late final _name = TextEditingController(text: widget.initial.fullName);
  late final _group = TextEditingController(text: widget.initial.group);
  late String? _birth = widget.initial.birthDate;
  late String? _gender = widget.initial.gender;
  late final _tags = {...widget.initial.tags};
  final _scroll = ScrollController();
  void _go(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _save() => widget.onDone(
    widget.initial.copyWith(
      fullName: _name.text.trim(),
      clearFullName: _name.text.trim().isEmpty,
      group: _group.text.trim().toUpperCase(),
      clearGroup: _group.text.trim().isEmpty,
      birthDate: _birth,
      gender: _gender,
      tags: _tags.toList(),
      completed: true,
    ),
  );
  @override
  void dispose() {
    _name.dispose();
    _group.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final interests =
        ref.watch(interestOptionsProvider).value ??
        [
          for (final item in Catalogs.interests)
            InterestOption(item.title, 'Общее'),
        ];
    return Scaffold(
      appBar: _step == 0
          ? null
          : AppBar(
              title: const Text('Знакомство'),
              leading: IconButton(
                tooltip: 'Назад',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _go(_step - 1),
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _step == 3 ? _save : () => _go(_step + 1),
                  child: Text(
                    _step == 0
                        ? 'Давайте знакомиться'
                        : _step == 3
                        ? 'Открыть ленту'
                        : 'Далее',
                  ),
                ),
              ),
              TextButton(
                onPressed: _save,
                child: Text(_step == 0 ? 'Сразу в ленту' : 'Настроить позже'),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(24),
          children: [
            if (_step == 0) ...[
              const SizedBox(height: 12),
              Icon(
                Icons.school_outlined,
                size: 64,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 20),
              Text(
                'Поиск МИРЭА',
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Находите события и стажировки, подавайте заявки и участвуйте в опросах.',
              ),
              const SizedBox(height: 24),
              Text(
                'Зачем заполнять профиль?',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Мы подберём рекомендации и подставим ваши данные в анкеты. Перед отправкой их можно изменить.',
              ),
              const SizedBox(height: 16),
              Text(
                'Профиль хранится на устройстве. Аккаунт не нужен.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              Text('Шаг $_step из 3', style: theme.textTheme.labelLarge),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _step / 3),
              const SizedBox(height: 24),
              if (_step == 1) ...[
                Text(
                  'Как к вам обращаться?',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Необязательные данные для автозаполнения анкет. Их можно изменить в профиле.',
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'ФИО'),
                ),
                const SizedBox(height: 20),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cake_outlined),
                  title: const Text('Дата рождения'),
                  subtitle: Text(_birth ?? 'Не указана'),
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(_birth ?? '') ?? DateTime(2005),
                      firstDate: DateTime(1900),
                      lastDate: DateTime.now(),
                    );
                    if (mounted && date != null) {
                      setState(
                        () => _birth = date.toIso8601String().split('T').first,
                      );
                    }
                  },
                ),
                const SizedBox(height: 12),
                const Text('Пол'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in const [
                      ('male', 'Мужской'),
                      ('female', 'Женский'),
                    ])
                      ChoiceChip(
                        label: Text(item.$2),
                        selected: _gender == item.$1,
                        onSelected: (on) =>
                            setState(() => _gender = on ? item.$1 : null),
                      ),
                  ],
                ),
              ],
              if (_step == 2) ...[
                Text('Где вы учитесь?', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 24),
                GroupField(controller: _group),
                const SizedBox(height: 24),
                const Text(
                  'Группа поможет подобрать материалы для вашего института и курса. Курс и семестр рассчитываются автоматически, институт и кафедра — по справочнику.',
                ),
              ],
              if (_step == 3) ...[
                Text(
                  'Что вам интересно?',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text('Выберите темы для вашей ленты.'),
                for (final group in groupInterests(interests).entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 20, bottom: 8),
                    child: Text(group.key, style: theme.textTheme.titleMedium),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final tag in group.value)
                        FilterChip(
                          label: Text(tag),
                          selected: _tags.contains(tag),
                          onSelected: (on) => setState(() {
                            on ? _tags.add(tag) : _tags.remove(tag);
                          }),
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}
