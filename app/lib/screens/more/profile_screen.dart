import '../../core/widgets/group_field.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_scroll.dart';
import '../../core/widgets/glass_back_button.dart';
import '../../core/widgets/settings_list.dart';
import '../../data/catalogs.dart';
import '../../data/local_store.dart';
import '../../data/models.dart';
import '../../data/interest_option.dart';
import '../../state/providers.dart';

/// Локальный профиль студента. Каждая строка открывается и правится отдельно.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    return Scaffold(
      appBar: AppBar(
        title: const ScreenTitle('Профиль'),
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
          const _Section('ЛИЧНЫЕ ДАННЫЕ'),
          SettingsGroup(
            children: [
              SettingsTile(
                icon: Icons.person_rounded,
                title: 'ФИО',
                subtitle: profile.fullName ?? 'Не указано',
                onTap: () => _editText(
                  context,
                  ref,
                  profile,
                  title: 'ФИО',
                  value: profile.fullName ?? '',
                  hint: 'Фамилия Имя Отчество',
                  apply: (v) => v.isEmpty
                      ? profile.copyWith(clearFullName: true)
                      : profile.copyWith(fullName: v),
                ),
              ),
              SettingsTile(
                icon: Icons.cake_outlined,
                title: 'Дата рождения',
                subtitle: profile.birthDate ?? 'Не указана',
                onTap: () async {
                  if (profile.birthDate != null) {
                    final action = await showModalBottomSheet<String>(
                      context: context,
                      showDragHandle: true,
                      builder: (sheetContext) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListTile(
                              title: const Text('Изменить дату'),
                              onTap: () => Navigator.pop(sheetContext, 'edit'),
                            ),
                            ListTile(
                              title: const Text('Удалить дату'),
                              onTap: () => Navigator.pop(sheetContext, 'clear'),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (!context.mounted || action == null) return;
                    if (action == 'clear') {
                      await ref
                          .read(profileProvider.notifier)
                          .save(profile.copyWith(clearBirthDate: true));
                      return;
                    }
                  }
                  final date = await showDatePicker(
                    context: context,
                    initialDate:
                        DateTime.tryParse(profile.birthDate ?? '') ??
                        DateTime(2005),
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now(),
                  );
                  if (date != null && context.mounted) {
                    await ref
                        .read(profileProvider.notifier)
                        .save(
                          profile.copyWith(
                            birthDate: date.toIso8601String().substring(0, 10),
                          ),
                        );
                  }
                },
              ),
              SettingsTile(
                icon: Icons.person_outline,
                title: 'Пол',
                subtitle: profile.gender == 'female'
                    ? 'Женский'
                    : profile.gender == 'male'
                    ? 'Мужской'
                    : 'Не указан',
                onTap: () async {
                  final value = await showModalBottomSheet<String>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => _ChoiceSheet(
                      title: 'Пол',
                      selected: profile.gender,
                      choices: const [
                        ('female', 'Женский'),
                        ('male', 'Мужской'),
                      ],
                    ),
                  );
                  if (value != null && context.mounted) {
                    await ref
                        .read(profileProvider.notifier)
                        .save(
                          profile.copyWith(
                            gender: value,
                            clearGender: value.isEmpty,
                          ),
                        );
                  }
                },
              ),
              SettingsTile(
                icon: Icons.badge_outlined,
                title: 'Группа',
                subtitle: profile.group ?? 'Не указана',
                onTap: () => _editGroup(context, ref, profile),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _Section('ОБРАЗОВАНИЕ'),
          SettingsGroup(
            children: [
              SettingsTile(
                icon: Icons.school_rounded,
                title: 'Институт',
                // Подпись — из справочника БД: панель правит названия,
                // профиль следует за ней, как и опрос при входе.
                subtitle: _instituteLabel(ref, profile),
                onTap: profile.group == null
                    ? () => _pickInstitute(context, ref, profile)
                    : null,
              ),
              if (profile.direction?.isNotEmpty == true)
                SettingsTile(icon: Icons.route_outlined, title: 'Направление', subtitle: profile.direction!, onTap: null),
              SettingsTile(
                icon: Icons.chair_rounded,
                title: 'Кафедра',
                subtitle: profile.department ?? 'Не указана',
                onTap: profile.group != null
                    ? null
                    : () => _editText(
                        context,
                        ref,
                        profile,
                        title: 'Кафедра',
                        value: profile.department ?? '',
                        hint: 'Например, КБ-11',
                        apply: (v) => v.isEmpty
                            ? profile.copyWith(clearDepartment: true)
                            : profile.copyWith(department: v),
                      ),
              ),
              SettingsTile(
                icon: Icons.layers_rounded,
                title: 'Уровень обучения',
                subtitle: _levelLabel(ref, profile),
                onTap: profile.group == null
                    ? () => _pickLevel(context, ref, profile)
                    : null,
              ),
              SettingsTile(
                icon: Icons.grade_rounded,
                title: 'Курс',
                subtitle: profile.course == null
                    ? 'Не указан'
                    : '${profile.course}-й курс'
                          ', ${profile.semester ?? profile.course! * 2 - 1}-й семестр',
                onTap: profile.group == null
                    ? () => _pickCourse(context, ref, profile)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _Section('ИНТЕРЕСЫ'),
          SettingsGroup(
            children: [
              SettingsTile(
                icon: Icons.auto_awesome_rounded,
                title: 'Интересы',
                // Теги в профиле — сами значения (титулы), не id:
                // подпись и шторка используют один и тот же список из БД.
                subtitle: _interestsLabel(ref, profile),
                onTap: () => _pickInterests(context, ref, profile),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Данные профиля хранятся на устройстве и помогают настроить ленту.',
              style: AppText.footnote.copyWith(
                color: AppColors.secondaryLight,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _editGroup(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) async {
    final controller = TextEditingController(text: profile.group);
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Учебная группа'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: GroupField(controller: controller),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !context.mounted) return;
    final found = await ref.read(profileProvider.notifier).setGroup(value);
    if (!found && value.trim().isNotEmpty && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Группа сохранена. Данные обучения пока не найдены в справочнике.',
          ),
        ),
      );
    }
  }

  /// Выбор курса: шторка 1–6.
  static Future<void> _pickCourse(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) async {
    final value = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => _ChoiceSheet(
        title: 'Курс',
        selected: profile.course?.toString(),
        choices: [for (var i = 1; i <= 6; i++) ('$i', '$i-й курс')],
      ),
    );
    if (value == null || !context.mounted) return;
    await ref
        .read(profileProvider.notifier)
        .save(
          value.isEmpty
              ? profile.copyWith(clearCourse: true)
              : profile.copyWith(course: int.parse(value)),
        );
  }

  /// Правка текстового поля профиля (ФИО, группа): диалог с полем ввода.
  /// Пустая строка = «не указывать»: поле снимается.
  static Future<void> _editText(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile, {
    required String title,
    required String value,
    required String hint,
    required StudentProfile Function(String) apply,
  }) async {
    final controller = TextEditingController(text: value);
    final result = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.field),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(d).pop(controller.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !context.mounted) return;
    await ref.read(profileProvider.notifier).save(apply(result));
  }

  /// Подпись «Институт»: справочник БД (short), запас — из кода.
  static String _instituteLabel(WidgetRef ref, StudentProfile profile) {
    if (profile.institute == null) return 'Не указан';
    final db = ref.watch(onboardingCatalogProvider).value;
    final list =
        db?.institutes ??
        [
          for (final i in Catalogs.institutes)
            InstituteRef(code: i.id, title: i.title, short: i.short),
        ];
    return list
            .where((i) => i.code == profile.institute)
            .map((i) => i.short)
            .firstOrNull ??
        'Не указан';
  }

  /// Подпись «Уровень обучения»: справочник БД.
  static String _levelLabel(WidgetRef ref, StudentProfile profile) {
    if (profile.level == null) return 'Не указан';
    final db = ref.watch(onboardingCatalogProvider).value;
    final list =
        db?.levels ??
        [for (final l in Catalogs.levels) LevelRef(code: l.id, title: l.title)];
    return list
            .where((l) => l.code == profile.level)
            .map((l) => l.title)
            .firstOrNull ??
        'Не указан';
  }

  /// Подпись «Интересы»: список БД, значения профиля уже титулы.
  static String _interestsLabel(WidgetRef ref, StudentProfile profile) {
    if (profile.tags.isEmpty) return 'Не выбраны';
    final db =
        ref.watch(interestsProvider).value ??
        Catalogs.interests.map((i) => i.title).toList();
    return profile.tags
        .map((t) => db.contains(t) ? t : t) // титул и есть значение
        .join(' · ');
  }

  /// Пустая строка = «не указывать»: снимаем поле, а не молча оставляем старое.
  static Future<void> _pickInstitute(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) async {
    final catalog = ref.read(onboardingCatalogProvider).value;
    final institutes =
        catalog?.institutes ??
        [
          for (final i in Catalogs.institutes)
            InstituteRef(code: i.id, title: i.title, short: i.short),
        ];
    final value = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => _ChoiceSheet(
        title: 'Институт',
        selected: profile.institute,
        choices: [for (final i in institutes) (i.code, i.short)],
      ),
    );
    if (value == null || !context.mounted) return;
    await ref
        .read(profileProvider.notifier)
        .save(
          value.isEmpty
              ? profile.copyWith(clearInstitute: true)
              : profile.copyWith(institute: value),
        );
  }

  static Future<void> _pickLevel(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) async {
    final catalog = ref.read(onboardingCatalogProvider).value;
    final levels =
        catalog?.levels ??
        [for (final l in Catalogs.levels) LevelRef(code: l.id, title: l.title)];
    final value = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => _ChoiceSheet(
        title: 'Уровень обучения',
        selected: profile.level,
        choices: [for (final l in levels) (l.code, l.title)],
      ),
    );
    if (value == null || !context.mounted) return;
    await ref
        .read(profileProvider.notifier)
        .save(
          value.isEmpty
              ? profile.copyWith(clearLevel: true)
              : profile.copyWith(level: value),
        );
  }

  static Future<void> _pickInterests(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) async {
    final value = await showModalBottomSheet<List<String>>(
      context: context,
      showDragHandle: true,
      builder: (_) => _InterestsSheet(selected: profile.tags),
    );
    if (value == null || !context.mounted) return;
    await ref
        .read(profileProvider.notifier)
        .save(profile.copyWith(tags: value));
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text,
      style: AppText.section.copyWith(color: AppColors.secondaryLight),
    ),
  );
}

/// Список вариантов с «Не указывать» в конце.
class _ChoiceSheet extends StatelessWidget {
  const _ChoiceSheet({
    required this.title,
    required this.selected,
    required this.choices,
  });

  final String title;
  final String? selected;
  final List<(String, String)> choices;

  @override
  Widget build(BuildContext context) {
    // RadioGroup владеет значением и обработкой нажатий: сами RadioListTile
    // в Flutter 3.47 groupValue/onChanged больше не принимают (deprecated).
    // Пустая строка = «не указывать», поэтому незаполненное поле и подсвечено
    // правильно, и снимается одним нажатием.
    return RadioGroup<String>(
      groupValue: selected ?? '',
      onChanged: (value) {
        if (value != null) Navigator.of(context).pop(value);
      },
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(title, style: AppText.title),
            ),
            for (final c in choices)
              RadioListTile<String>(value: c.$1, title: Text(c.$2)),
            const RadioListTile<String>(value: '', title: Text('Не указывать')),
          ],
        ),
      ),
    );
  }
}

class _InterestsSheet extends ConsumerStatefulWidget {
  const _InterestsSheet({required this.selected});
  final List<String> selected;

  @override
  ConsumerState<_InterestsSheet> createState() => _InterestsSheetState();
}

class _InterestsSheetState extends ConsumerState<_InterestsSheet> {
  late final Set<String> chosen = widget.selected.toSet();

  @override
  Widget build(BuildContext context) {
    // Значения профиля — сами титулы из справочника БД: сверка прямая,
    // без конверсии id → title (раньше лист сверялся по id локального
    // каталога и «терял» выбранные теги после правок в панели).
    final options =
        ref.watch(interestOptionsProvider).value ??
        [
          for (final item in Catalogs.interests)
            InterestOption(item.title, 'Общее'),
        ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Интересы', style: AppText.title),
            const SizedBox(height: 12),
            for (final group in groupInterests(options).entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Text(
                  group.key,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in group.value)
                    FilterChip(
                      label: Text(t),
                      selected: chosen.contains(t),
                      onSelected: (on) => setState(() {
                        on ? chosen.add(t) : chosen.remove(t);
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(chosen.toList()),
              child: const Text('Готово'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Короткая сводка для строки в «Ещё».
///
/// Проверяется [StudentProfile.hasAnswers], а не `completed`: флаг ставится
/// и при пропуске опроса, и тогда подпись врала «Заполнен».
///
/// Подписи института/уровня — из справочника БД (как в опросе): после
/// правки названий в панели сводка не врёт устаревшим названием.
String profileSummary(
  StudentProfile profile,
  List<InstituteRef> institutes,
  List<LevelRef> levels,
) {
  if (!profile.hasAnswers) return 'Не заполнен — нажмите, чтобы настроить';
  return [
    if (profile.institute != null)
      institutes
              .where((i) => i.code == profile.institute)
              .map((i) => i.short)
              .firstOrNull ??
          '—',
    if (profile.department != null) profile.department,
    if (profile.course != null) '${profile.course} курс',
    if (profile.level != null)
      levels
              .where((l) => l.code == profile.level)
              .map((l) => l.title)
              .firstOrNull ??
          '—',
    if (profile.tags.isNotEmpty) '${profile.tags.length} интересов',
  ].join(' · ');
}
