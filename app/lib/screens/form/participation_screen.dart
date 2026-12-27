import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/form_history.dart';
import '../../state/providers.dart';

class ParticipationScreen extends ConsumerStatefulWidget {
  const ParticipationScreen({
    super.key,
    required this.entry,
    this.justSubmitted = false,
  });
  final FormSubmission entry;
  final bool justSubmitted;

  @override
  ConsumerState<ParticipationScreen> createState() =>
      _ParticipationScreenState();
}

class _ParticipationScreenState extends ConsumerState<ParticipationScreen> {
  late FormSubmission item = widget.entry;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (!widget.justSubmitted) _sync();
  }

  Future<void> _sync({bool cancel = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final history = ref.read(formSubmissionsProvider.notifier);
    final updated = await ref
        .read(postsRepoProvider)
        .updateParticipation(item, cancel: cancel);
    if (updated != null) await history.add(updated);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (updated != null) {
        item = updated;
      } else {
        error = cancel
            ? 'Не удалось подтвердить отмену. Обновите статус.'
            : 'Статус не обновился. Показаны сохранённые данные.';
      }
    });
  }

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Отменить регистрацию?'),
        content: const Text('Ваше место освободится.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Оставить регистрацию'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Отменить регистрацию'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _sync(cancel: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const base = String.fromEnvironment(
      'POCKETBASE_URL',
      defaultValue: 'https://vmt-mireacareer.l1ratch.ru',
    );
    final active =
        item.registered &&
        item.state == 'confirmed' &&
        !item.isPast(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: Text(
          item.registered
              ? (active && item.ticket.isNotEmpty
                    ? 'Мой билет'
                    : 'Моя регистрация')
              : 'Моя заявка',
        ),
        actions: [
          IconButton(
            onPressed: busy ? null : () => _sync(),
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить статус',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 12),
          Text(item.title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(
            item.statusLabel,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          if (item.comment.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Комментарий организатора'),
              subtitle: Text(item.comment),
            ),
          if (widget.justSubmitted && item.successText?.isNotEmpty == true)
            Text(item.successText!),
          if (item.registered) ...[
            if (item.eventDate != null)
              Text(
                MaterialLocalizations.of(context)
                    .formatFullDate(item.eventDate!.toLocal()),
              ),
            if (item.venue != null) Text(item.venue!),
          ],
          if (active && item.ticket.isNotEmpty) ...[
            const SizedBox(height: 20),
            Center(
              child: QrImageView(
                data:
                    '$base/console/#/form?id=${item.formId}&section=registrations&sub=answers&ticket=${item.ticket}',
                backgroundColor: Colors.white,
                size: 244,
                padding: const EdgeInsets.all(18),
                semanticsLabel: 'Билет для проверки на входе',
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              item.ticket,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const Text('Покажите код на входе', textAlign: TextAlign.center),
          ],
          const SizedBox(height: 22),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Мои ответы'),
            children: [
              for (final answer in item.answers.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.questionLabel(answer.key)),
                  subtitle: Text(FormSubmission.answerText(answer.value)),
                ),
            ],
          ),
          if (active)
            TextButton(
              onPressed: busy ? null : _cancel,
              child: const Text('Отменить регистрацию'),
            ),
          if (widget.justSubmitted)
            FilledButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Готово'),
            ),
        ],
      ),
    );
  }
}
