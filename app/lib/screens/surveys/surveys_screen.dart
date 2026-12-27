import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/pinned_header_screen.dart';
import '../../core/widgets/survey_card.dart';
import '../../core/theme/app_theme.dart';
import '../../state/providers.dart';

class SurveysScreen extends ConsumerWidget {
  const SurveysScreen({super.key, this.showBack = false});
  final bool showBack;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surveys = ref.watch(surveyFormsProvider);
    final visible = (surveys.value ?? []).where((f) => !f.isExpired);
    final forms = [
      ...visible.where((f) => !f.isFinished),
      ...visible.where((f) => f.isFinished),
    ];
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);
    Future<void> refresh() async {
      ref.invalidate(surveyFormsProvider);
      await ref.read(surveyFormsProvider.future);
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: refresh,
        child: PinnedHeaderScreen(
          title: 'Опросы',
          showBack: showBack,
          onRefresh: refresh,
          slivers: [
            if (surveys.isLoading)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            if (surveys.hasError)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: TextButton(
                    onPressed: refresh,
                    child: const Text('Не удалось загрузить. Повторить'),
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 12, pad, 24),
              sliver: SliverList.separated(
                itemCount: forms.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => SurveyCard(form: forms[i]),
              ),
            ),
            if (!surveys.isLoading && !surveys.hasError && forms.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('Активных опросов пока нет')),
              ),
          ],
        ),
      ),
    );
  }
}
