import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/local_store.dart';
import '../../data/interest_option.dart';
import '../../data/catalogs.dart';
import '../../state/providers.dart';

/// A short setup; personal data remains optional and editable in Profile.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.initial, required this.onDone});
  final StudentProfile initial;
  final ValueChanged<StudentProfile> onDone;
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}
class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final _group = TextEditingController(text: widget.initial.group);
  late final _tags = {...widget.initial.tags};
  @override
  void dispose() { _group.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final interests = ref.watch(interestOptionsProvider).value ??
      [for (final item in Catalogs.interests) InterestOption(item.title, 'Общее')];
    return Scaffold(bottomNavigationBar: SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: double.infinity, child: FilledButton(onPressed: () => widget.onDone(widget.initial.copyWith(
          group: _group.text.trim().toUpperCase(), clearGroup: _group.text.trim().isEmpty,
          tags: _tags.toList(), completed: true)), child: const Text('Открыть ленту'))),
        TextButton(onPressed: () => widget.onDone(widget.initial.copyWith(completed: true)),
          child: const Text('Настроить позже')),
      ]),
    )), body: SafeArea(child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 32),
        Text('Поиск МИРЭА', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 12),
        const Text('События института, карьерные возможности и опросы. Всё доступно без регистрации.'),
        const SizedBox(height: 32),
        TextField(controller: _group, textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Учебная группа',
            hintText: 'БИСО-02-23', helperText: 'Поможет подобрать события для вашего курса')),
        const SizedBox(height: 28),
        Text('Что вам интересно?', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        for (final group in groupInterests(interests).entries) ...[
          Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(group.key,
            style: Theme.of(context).textTheme.labelLarge)),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final tag in group.value) FilterChip(label: Text(tag), selected: _tags.contains(tag),
              onSelected: (selected) => setState(() { selected ? _tags.add(tag) : _tags.remove(tag); })),
          ]),
        ],
        const SizedBox(height: 16),
        const Text('Профиль хранится на устройстве. Перед отправкой анкеты вы увидите все запрашиваемые данные.',
          style: TextStyle(fontSize: 13)),
      ],
    )));
  }
}
