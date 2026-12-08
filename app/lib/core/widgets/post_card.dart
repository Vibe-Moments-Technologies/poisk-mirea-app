import 'package:flutter/material.dart';
import '../../data/catalogs.dart';
import '../../data/models.dart';
import '../format.dart';
import '../theme/app_theme.dart';
import 'content_card.dart';
import 'post_image.dart';

/// Title and facts use the full width; the cover never squeezes the title.
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, required this.onTap, this.typeTitle});
  final Post post;
  final VoidCallback onTap;
  final String? typeTitle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final career = post.type == 'vacancy' || post.type == 'internship';
    final muted = theme.colorScheme.onSurfaceVariant;
    return ContentCard(onTap: onTap, child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(career ? Icons.work_outline : Icons.event_outlined,
            size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(typeTitle ?? Catalogs.postTypeTitle(post.type),
            style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary))),
          if (post.startDate != null) Text(dateShort(post.startDate!),
            style: theme.textTheme.labelMedium?.copyWith(color: muted)),
        ]),
        if (!career && (post.imageUrl ?? '').isNotEmpty) ...[
          const SizedBox(height: 12),
          AspectRatio(aspectRatio: 2.25, child: PostCover(post: post, size: null, radius: 12)),
        ],
        const SizedBox(height: 12),
        Text(post.title, style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 18, fontWeight: FontWeight.w600, height: 1.3), maxLines: 3, overflow: TextOverflow.ellipsis),
        if ((post.authorLabel ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(post.authorLabel!, style: theme.textTheme.bodySmall?.copyWith(color: muted),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 6, children: [
          if (Catalogs.formats[post.format] != null)
            Text(Catalogs.formats[post.format]!, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          if (post.campuses.isNotEmpty)
            Text(Catalogs.campusTitle(post.campuses.first), style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          if (urgencyLabel(post.endDate) != null)
            Text('До окончания ${urgencyLabel(post.endDate)}', style: theme.textTheme.bodySmall?.copyWith(color: AppColors.warning)),
        ]),
      ],
    ));
  }
}

class PostCardSkeleton extends StatelessWidget {
  const PostCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: Container(
    height: 180, decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.card)),
    padding: const EdgeInsets.all(16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final width in [100.0, double.infinity, 180.0])
        Container(width: width, height: 16, margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(color: AppColors.placeholder(Theme.of(context).brightness),
            borderRadius: BorderRadius.circular(4))),
    ]),
  ));
}

