import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_route.dart';
import '../format.dart';
import '../theme/app_theme.dart';
import '../../data/app_http_client.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../screens/form/form_screen.dart';

class SurveyCard extends ConsumerWidget {
  const SurveyCard({super.key, required this.form});
  final FormDefinition form;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final submitted = ref.watch(hasSubmittedFormProvider(form.id));
    final opened = ref.watch(localStoreProvider).hasOpenedForm(form.id);
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          ref.read(localStoreProvider).markFormOpened(form.id);
          Navigator.of(context).push(appRoute(context, FormScreen(form: form)));
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.fact_check_outlined,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(child: _SurveyTypeLabel()),
                  if (form.isFinished)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_rounded,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        const Text('Завершён', style: AppText.caption),
                      ],
                    )
                  else
                    _SurveyUrgency(end: form.endDate),
                ],
              ),
              if ((form.imageUrl ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 144,
                  width: double.infinity,
                  child: _SurveyCover(
                    url: form.imageUrl,
                    dim: form.isFinished,
                    size: double.infinity,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                form.title,
                style: AppText.headline,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              if ((form.authorName ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  form.authorName!,
                  style: AppText.footnote.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    form.isAnonSurvey ? 'Анонимный' : 'Не анонимный',
                    style: AppText.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (!form.isFinished && form.endDate != null)
                    Text(
                      'до ${dateShort(form.endDate!)}',
                      style: AppText.caption,
                    ),
                  if (submitted || opened)
                    _FormStatusLabel(
                      status: submitted
                          ? _FormVisitStatus.sent
                          : _FormVisitStatus.opened,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SurveyCover extends StatelessWidget {
  const _SurveyCover({required this.url, required this.dim, this.size});

  final String? url;
  final bool dim;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: AppColors.placeholder(Theme.of(context).brightness),
      child: Center(
        child: Icon(
          Icons.poll_rounded,
          color: dim
              ? AppColors.secondaryLight
              : Theme.of(context).colorScheme.primary,
          size: 30,
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      child: SizedBox(
        width: size,
        height: size,
        child: (url == null || url!.isEmpty)
            ? placeholder
            : AppNetworkImage(
                url: url!,
                fit: BoxFit.cover,
                width: size,
                height: size,
                placeholder: placeholder,
                errorWidget: placeholder,
              ),
      ),
    );
  }
}

/// Тип публикации: точка + «ОПРОС», как у постов.
///
/// Анонимность — свойство опроса, а не отдельный тип: она показывается
/// ТОЛЬКО в нижней строке метаданных (глаз / перечёркнутый глаз).
class _SurveyTypeLabel extends StatelessWidget {
  const _SurveyTypeLabel();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: AppColors.forPostType(
              'survey',
              Theme.of(context).brightness,
            ),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          'ОПРОС',
          style: AppText.caption.copyWith(
            color: AppColors.secondaryLight,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}

/// Плашка срочности опроса: «Осталось N дней» у дедлайна — та же
/// логика, что у постов ([urgencyLabel]).
class _SurveyUrgency extends StatelessWidget {
  const _SurveyUrgency({required this.end});
  final DateTime? end;

  @override
  Widget build(BuildContext context) {
    final label = urgencyLabel(end);
    if (label == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, size: 13, color: AppColors.warning),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: AppText.caption.copyWith(
                color: AppColors.warning,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

enum _FormVisitStatus { opened, sent }

class _FormStatusLabel extends StatelessWidget {
  const _FormStatusLabel({required this.status});
  final _FormVisitStatus status;

  @override
  Widget build(BuildContext context) {
    final sent = status == _FormVisitStatus.sent;
    final color = sent ? AppColors.success : AppColors.danger;
    final text = sent ? 'отправлено' : 'не отправлено';
    return Text(
      text,
      style: AppText.caption.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
