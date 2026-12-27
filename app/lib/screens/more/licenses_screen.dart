import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_scroll.dart';
import '../../core/widgets/glass_back_button.dart';

/// Экран «Лицензии»: атрибуция открытых компонентов.
///
/// Юридическое требование MIT/BSD/Apache — сохранять уведомление об
/// авторстве в распространяемом продукте. Текст лицензий на английском:
/// юридические формулировки не переводятся (перевод меняет смысл).
///
/// Список собран из app/pubspec.lock (113 пакетов) и их LICENSE-файлов.
/// Пакеты сгруппированы по правообладателю: иначе экран из 113 строк
/// был бы нечитаем. Все лицензии — MIT, BSD-3-Clause или Apache-2.0;
/// компонентов с GPL/AGPL/SSPL в приложении НЕТ.
class LicensesScreen extends StatelessWidget {
  const LicensesScreen({super.key});

  /// (Заголовок группы, правообладатель, лицензия, пакеты)
  static const _groups = <(String, String, String, String)>[
    (
      'Flutter & Dart SDK',
      'Google LLC / The Flutter Authors / the Dart project authors',
      'BSD 3-Clause License',
      'flutter, flutter_localizations, flutter_test, flutter_web_plugins, '
      'sky_engine, Dart SDK, async, collection, convert, crypto, ffi, io, '
      'meta, path, typed_data, vector_math, vm_service и другие пакеты '
      'из Flutter SDK',
    ),
    (
      'flutter_riverpod / riverpod / state_notifier',
      'Remi Rousselet, Thomas Burkhart',
      'MIT License',
      'flutter_riverpod 3.4.3, riverpod 3.4.3, state_notifier 1.0.0',
    ),
    (
      'intl',
      'the Dart project authors',
      'BSD 3-Clause License',
      'intl 0.20.3 — локализация даты и времени',
    ),
    (
      'shared_preferences, url_launcher, path_provider',
      'The Flutter Authors (Google LLC)',
      'BSD 3-Clause License',
      'shared_preferences, url_launcher, path_provider и их '
      'платформенные реализации (Android, iOS, Linux, macOS, Windows, Web)',
    ),
    (
      'Sentry',
      'Sentry (Functional Software, Inc.) / The Chromium Authors',
      'MIT License / BSD 3-Clause License',
      'sentry_flutter, sentry, sentry_dart_plugin',
    ),
    (
      'Yandex AppMetrica',
      'Yandex LLC',
      'Yandex AppMetrica SDK License Agreement',
      'appmetrica_plugin и нативные Android/iOS SDK',
    ),
    (
      'package_info_plus',
      'The Chromium Authors',
      'BSD 3-Clause License',
      'package_info_plus, package_info_plus_platform_interface',
    ),
    (
      'Дарт-пакеты сообщества',
      'Разные авторы (см. LICENSE в каждом пакете)',
      'MIT / BSD 3-Clause / Apache 2.0',
      'uuid, yaml (MIT); win32, properties, ffi_leak_tracker (BSD); '
      'ansicolor, clock, injector, material_color_utilities (Apache 2.0); '
      'globbing, system_info2 (Andrew Mezoni, BSD 3-Clause)',
    ),
    (
      'Инструменты разработки',
      'Google LLC / Sentry / сообщество Dart',
      'BSD 3-Clause / MIT / Apache 2.0',
      'flutter_lints, lints, test, analyzer, coverage, watcher, '
      'sentry_dart_plugin — не попадают в готовое приложение',
    ),
    (
      'BoringSSL / OpenSSL',
      'The OpenSSL Project Authors',
      'Apache License 2.0 / OpenSSL License',
      'Криптография в сетевом стеке Flutter/Dart',
    ),
    (
      'Mozilla CA Certificate Store',
      'Mozilla Foundation',
      'Mozilla Public License 2.0',
      'Корневые сертификаты для TLS-соединений',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Лицензии'),
        titleTextStyle: AppText.headline,
        leading: const GlassBackButton(),
      ),
      body: ListView.separated(
        physics: AppScroll.plain,
        padding: EdgeInsets.fromLTRB(
          AppInsets.horizontal(MediaQuery.sizeOf(context).width),
          16,
          AppInsets.horizontal(MediaQuery.sizeOf(context).width),
          AppInsets.screenBottom(context),
        ),
        itemCount: _groups.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, i) {
          final (name, holder, license, packages) = _groups[i];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: AppText.headline),
              const SizedBox(height: 2),
              Text(
                'Copyright (c) $holder',
                style: AppText.footnote.copyWith(color: AppColors.secondaryLight),
              ),
              const SizedBox(height: 2),
              Text(license, style: AppText.body),
              const SizedBox(height: 4),
              Text(
                packages,
                style: AppText.footnote.copyWith(color: AppColors.secondaryLight),
              ),
            ],
          );
        },
      ),
    );
  }
}
