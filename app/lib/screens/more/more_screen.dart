import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pinned_header_screen.dart';
import '../../state/navigation_state.dart';
import 'about_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key, required this.onOpen});
  final ValueChanged<AppPage> onOpen;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dock = ref.watch(dockProvider);
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);
    final other = AppPage.values
        .where((p) => !p.fixed && !dock.contains(p))
        .toList();
    void push(Widget page) =>
        Navigator.of(context).push(appRoute(context, page));
    return Scaffold(
      body: PinnedHeaderScreen(
        title: 'Другое',
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 24),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  for (final (label, icon, page)
                      in <(String, IconData, Widget)>[
                        (
                          'Профиль',
                          Icons.person_outline_rounded,
                          const ProfileScreen(),
                        ),
                        (
                          'Настройки',
                          Icons.tune_rounded,
                          const SettingsScreen(),
                        ),
                        (
                          'О проекте',
                          Icons.info_outline_rounded,
                          const AboutScreen(),
                        ),
                      ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        icon,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(label, style: AppText.headline),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => push(page),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 260,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent:
                    146 * MediaQuery.textScalerOf(context).scale(14) / 14,
              ),
              itemCount: other.length,
              itemBuilder: (_, i) => _PageTile(
                label: other[i].label,
                icon: other[i].icon,
                onTap: () => onOpen(other[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 28, color: scheme.primary),
              ),
              const SizedBox(height: 12),
              Text(label, style: AppText.headline, textAlign: TextAlign.start),
            ],
          ),
        ),
      ),
    );
  }
}
