import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/providers.dart';
import 'favorites/favorites_screen.dart';
import 'home/home_screen.dart';
import 'more/more_screen.dart';
import 'onboarding/onboarding_screen.dart';
import 'services/services_screen.dart';

class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key});
  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell> {
  int _index = 0;
  final _controllers = List.generate(4, (_) => ScrollController());
  static const _screens = [HomeScreen(), ServicesScreen(), SavedScreen(), MoreScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(profileProvider).completed) {
        ref.read(profileProvider.notifier).refreshGroupDetails();
      }
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers) { controller.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    if (!profile.completed) {
      return OnboardingScreen(initial: profile,
        onDone: (p) async {
          final notifier = ref.read(profileProvider.notifier);
          await notifier.save(p);
          if (p.group != null && p.group!.isNotEmpty) await notifier.setGroup(p.group!);
        });
    }
    return Scaffold(
      body: IndexedStack(index: _index, children: [
        for (var i = 0; i < _screens.length; i++)
          PrimaryScrollController(controller: _controllers[i], child: _screens[i]),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) {
          if (index == _index && _controllers[index].hasClients) {
            _controllers[index].animateTo(0,
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOut);
          } else { setState(() => _index = index); }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Лента'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Сервисы'),
          NavigationDestination(icon: Icon(Icons.bookmark_border), selectedIcon: Icon(Icons.bookmark), label: 'Сохранённое'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Профиль'),
        ],
      ),
    );
  }
}
