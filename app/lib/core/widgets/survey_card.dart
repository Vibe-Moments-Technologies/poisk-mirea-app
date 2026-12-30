import 'campus.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_route.dart';
import 'fact_chip.dart';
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
    final url = form.imageUrl?.trim();
    final illustrated = url != null && url.isNotEmpty;
    final accent = illustrated ? Colors.white : scheme.primary;
    final secondary = illustrated ? Colors.white : scheme.onSurfaceVariant;
    final surface = Color.alphaBlend(
      (form.isAnonSurvey ? const Color(0xff54c7b2) : scheme.primary).withValues(
        alpha: .10,
      ),
      scheme.surface,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          if (illustrated)
            Positioned.fill(
              child: AppNetworkImage(url: url, fit: BoxFit.cover),
            ),
          if (illustrated)
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Color(0x9409132b),
                      Color(0xb509132b),
                      Color(0xdb09132b),
                    ],
                    stops: [0, .45, 1],
                  ),
                ),
              ),
            ),
          Material(
            color: illustrated ? Colors.transparent : surface,
            child: InkWell(
              onTap: () {
                ref.read(localStoreProvider).markFormOpened(form.id);
                Navigator.of(context)
                    .push(appRoute(context, FormScreen(form: form)));
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        campusArt('talk', size: 34),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'ОПРОС',
                              style: TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (form.isFinished)
                          FactChip(
                            'Завершён',
                            color: secondary,
                            icon: Icons.lock_rounded,
                          )
                        else
                          _SurveyUrgency(
                            end: form.endDate,
                            illustrated: illustrated,
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      form.title,
                      style: AppText.headline.copyWith(
                        color: illustrated ? Colors.white : null,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if ((form.authorName ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        form.authorName!,
                        style: AppText.footnote.copyWith(color: secondary),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 5,
                      runSpacing: 8,
                      children: [
                        FactChip(
                          form.isAnonSurvey ? 'Анонимный' : 'Не анонимный',
                          color: secondary,
                          icon: form.isAnonSurvey
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        if (!form.isFinished && form.endDate != null)
                          FactChip(
                            'до ${dateShort(form.endDate!)}',
                            icon: Icons.event_outlined,
                            color: secondary,
                          ),
                        if (!form.isFinished && (submitted || opened))
                          _FormStatusLabel(
                            illustrated: illustrated,
                            status: submitted
                                ? _FormVisitStatus.sent
                                : _FormVisitStatus.opened,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        form.isFinished
                            ? 'К итогам  →'
                            : submitted
                            ? (form.oneResponsePerDevice
                                  ? 'Мои ответы  →'
                                  : 'Ответить ещё раз  →')
                            : 'Ответить  →',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SurveyUrgency extends StatelessWidget {
  const _SurveyUrgency({required this.end, required this.illustrated});
  final bool illustrated;
  final DateTime? end;

  @override
  Widget build(BuildContext context) {
    final label = urgencyLabel(end);
    if (label == null) return const SizedBox.shrink();

    final tone = illustrated
        ? const Color(0xffffdf93)
        : Theme.of(context).brightness == Brightness.light
        ? const Color(0xff8c4700)
        : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: illustrated
            ? const Color(0xb009132b)
            : AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_rounded, size: 13, color: tone),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: AppText.caption.copyWith(
                color: tone,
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
  const _FormStatusLabel({required this.status, required this.illustrated});
  final bool illustrated;
  final _FormVisitStatus status;

  @override
  Widget build(BuildContext context) {
    final sent = status == _FormVisitStatus.sent;
    final color = illustrated
        ? Colors.white
        : (sent ? AppColors.success : AppColors.danger);
    final text = sent ? 'отправлено' : 'не отправлено';
    return FactChip(
      text,
      icon: sent ? Icons.check_circle_outline : Icons.edit_outlined,
      color: color,
    );
  }
}
