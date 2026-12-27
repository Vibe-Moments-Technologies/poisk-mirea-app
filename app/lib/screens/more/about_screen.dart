import 'dart:convert';

import '../../data/app_http_client.dart';
import '../../data/build_info.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_scroll.dart';
import '../../core/widgets/glass_back_button.dart';
import '../../core/widgets/settings_list.dart';
import 'licenses_screen.dart';

/// «О проекте»: о нас, поддержка, версия и лицензии, копирайт.
///
/// Экран полноценный, а не системный диалог: в `showAboutDialog` нельзя ни
/// разместить контакты, ни показать копирайт командной разработки.
/// Блок «Как это работает» убран (запрос пользователя): экран о проекте,
/// а не инструкция — назначение объясняет раздел «О нас».
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    return Scaffold(
      appBar: AppBar(
        title: const ScreenTitle('О проекте'),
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
          const SizedBox(height: 8),
          Center(
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    Icons.search_rounded,
                    size: 30,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text('Поиск МИРЭА', style: AppText.title),
                const SizedBox(height: 4),
                Text(
                  'Библиотека возможностей университета',
                  style: AppText.footnote.copyWith(
                    color: AppColors.secondaryLight,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _Section('О НАС'),
          Text(
            'Вакансии, стажировки, стипендии и события РТУ МИРЭА собраны '
            'в одной ленте. Приложение создано Vibe Moments Technologies '
            'совместно с университетом и работает без регистрации.',
            style: AppText.body.copyWith(height: 1.4),
          ),
          const SizedBox(height: 18),
          const _Section('АНАЛИТИКА'),
          Text(
            'AppMetrica получает технические сведения об устройстве и '
            'события использования приложения. Поисковые запросы, данные '
            'профиля и ответы анкет не отправляются. '
            'Геолокация и рекламные идентификаторы отключены. Сбои '
            'приложения передаются в Sentry.',
            style: AppText.body.copyWith(height: 1.4),
          ),
          const SizedBox(height: 18),
          const _Section('ПОДДЕРЖКА'),
          // Почта карьерного центра убрана (запрос пользователя): каналы
          // поддержки будут свои — бот в Telegram, сайт проекта, почта
          // ответственного. Пока оставляем сайт вуза.
          SettingsGroup(
            children: [
              SettingsTile(
                icon: Icons.language_rounded,
                title: 'Сайт университета',
                subtitle: 'mirea.ru',
                onTap: () => _openLink(context, 'https://mirea.ru'),
              ),
              // Появятся — добавим строками сюда:
              // «Написать в поддержку» (бот Telegram), «Сайт приложения».
            ],
          ),
          const SizedBox(height: 16),
          SettingsGroup(
            children: [
              SettingsTile(
                // Значок «обновить»: строка выглядит как действие —
                // и станет им, когда появится система контроля версий.
                icon: Icons.refresh_rounded,
                title: 'Версия',
                subtitle:
                    '${BuildInfo.version} · ${BuildInfo.channel} · ${BuildInfo.build}',
                onTap: () => _checkUpdate(context),
              ),
              SettingsTile(
                icon: Icons.commit_rounded,
                title: 'Коммит',
                subtitle: BuildInfo.commit == 'local'
                    ? 'Локальная сборка'
                    : BuildInfo.commit.substring(0, 7),
                onTap: BuildInfo.commit == 'local'
                    ? null
                    : () => _openLink(
                        context,
                        'https://github.com/${BuildInfo.repo}/commit/${BuildInfo.commit}',
                      ),
              ),
              SettingsTile(
                icon: Icons.description_outlined,
                title: 'Лицензии',
                subtitle: 'Используемые компоненты',
                onTap: () =>
                    Navigator.of(context)
                        .push(appRoute(context, const LicensesScreen())),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Center(child: _Copyright()),
        ],
      ),
    );
  }

  Future<void> _checkUpdate(BuildContext context) async {
    if (BuildInfo.channel != 'stable') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Тестовые сборки доступны в каталоге и GitHub Releases.',
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Проверяем обновления…')));
    try {
      final bytes = await AppHttpClient.instance.fetchBytes(
        BuildInfo.stableFeed,
      );
      if (bytes == null) throw StateError('Feed unavailable');
      final update = StableUpdate.parse(
        jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
        installedBuild: BuildInfo.build,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (update == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Установлена актуальная версия')),
        );
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('Доступна версия ${update.version}'),
          content: const Text(
            'Откройте страницу выпуска, чтобы посмотреть изменения и скачать обновление.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Позже'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialog);
                _openLink(context, update.url.toString());
              },
              child: const Text('Открыть выпуск'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось проверить обновления. Попробуйте позже.'),
        ),
      );
    }
  }

  /// Контекст передаётся явно: метод виджета не имеет поля `context`,
  /// а ScaffoldMessenger нужен именно этому экрану.
  Future<void> _openLink(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    // canLaunchUrl может вернуть false без явной регистрации схемы,
    // поэтому пробуем запуск напрямую
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть ссылку')),
      );
    }
  }
}

/// Копирайт: год запуска — 2026; далее — диапазон до года устройства.
/// Часы на телефоне могут врать в прошлое: меньше 2026 не показываем,
/// а равный год печатается одиночным значением, без «2026 – 2026».
class _Copyright extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final deviceYear = DateTime.now().year;
    final year = deviceYear < 2026 ? 2026 : deviceYear;
    final range = deviceYear > 2026 ? '2026 – $year' : '$year';

    return Text(
      '© РТУ МИРЭА, $range\n© Vibe Moments Technologies, $range',
      textAlign: TextAlign.center,
      style: AppText.caption.copyWith(
        color: AppColors.secondaryLight,
        height: 1.5,
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 10),
    child: Text(
      text,
      style: AppText.caption.copyWith(color: AppColors.secondaryLight),
    ),
  );
}
