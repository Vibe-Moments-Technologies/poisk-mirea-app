import 'package:flutter/material.dart';

import '../../data/catalogs.dart';
import '../../data/models.dart';
import '../format.dart';
import '../theme/app_theme.dart';
import 'content_card.dart';
import 'post_image.dart';
import 'fact_chip.dart';

/// Title and facts use the full width; the cover never squeezes the title.
class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.onTap,
    this.typeTitle,
  });
  final Post post;
  final VoidCallback onTap;
  final String? typeTitle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final career = post.type == 'vacancy' || post.type == 'internship';
    final muted = theme.colorScheme.onSurfaceVariant;
    return ContentCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FactChip(
                typeTitle ?? Catalogs.postTypeTitle(post.type),
                icon: career ? Icons.work_outline : Icons.event_outlined,
                color: theme.colorScheme.primary,
              ),
              if (post.startDate != null)
                FactChip(
                  dateShort(post.startDate!),
                  icon: Icons.calendar_today_outlined,
                ),
            ],
          ),
          if ((post.imageUrl ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 2.25,
              child: PostCover(post: post, size: null, radius: 12),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            post.title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          if ((post.authorLabel ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              post.authorLabel!,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (Catalogs.formats[post.format] != null)
                FactChip(
                  Catalogs.formats[post.format]!,
                  icon: post.format == 'online'
                      ? Icons.videocam_outlined
                      : Icons.place_outlined,
                ),
              if (post.campuses.isNotEmpty)
                FactChip(
                  Catalogs.campusTitle(post.campuses.first),
                  icon: Icons.location_on_outlined,
                ),
              if (urgencyLabel(post.endDate) != null)
                FactChip(
                  urgencyLabel(post.endDate)!,
                  icon: Icons.bolt_rounded,
                  color: AppColors.warning,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class PostCardSkeleton extends StatelessWidget {
  const PostCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: 180,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final width in [100.0, double.infinity, 180.0])
            Container(
              width: width,
              height: 16,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.placeholder(Theme.of(context).brightness),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    ),
  );
}
