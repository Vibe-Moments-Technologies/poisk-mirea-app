import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Shared interaction, spacing and surface for feed items and compact listings.
class ContentCard extends StatelessWidget {
  const ContentCard({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(AppRadius.card),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(
      padding: const EdgeInsets.all(16), child: child)),
  );
}
