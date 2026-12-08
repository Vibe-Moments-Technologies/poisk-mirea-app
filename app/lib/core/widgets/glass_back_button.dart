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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(6),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          shape: CircleBorder(side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          child: IconButton(
            icon: Icon(icon, size: 22, color: color ?? Theme.of(context).colorScheme.onSurface),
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
