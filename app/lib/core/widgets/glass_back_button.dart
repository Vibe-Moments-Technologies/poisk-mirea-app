import 'package:flutter/material.dart';

/// Непрозрачная контрастная кнопка для шапок и обложек.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  /// Цвет выбранного состояния; обычный берётся из темы.
  final Color? color;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 40,
      height: 40,
      child: IconButton.filledTonal(
        style: IconButton.styleFrom(
          fixedSize: const Size(40, 40),
          padding: EdgeInsets.zero,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: color ?? Theme.of(context).colorScheme.onSurface,
        ),
        icon: Icon(icon, size: 20),
        onPressed: onTap,
        tooltip: tooltip,
      ),
    ),
  );
}

/// Общая кнопка возврата на предыдущую страницу.
class GlassBackButton extends StatelessWidget {
  const GlassBackButton({super.key});

  @override
  Widget build(BuildContext context) => GlassIconButton(
    icon: Icons.arrow_back_ios_new_rounded,
    tooltip: 'Назад',
    onTap: () => Navigator.of(context).maybePop(),
  );
}
