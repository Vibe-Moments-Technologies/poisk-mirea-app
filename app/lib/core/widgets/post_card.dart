import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../data/app_analytics.dart';
import 'campus.dart';

import 'package:flutter/material.dart';

import '../../data/catalogs.dart';
import '../../data/models.dart';
import '../format.dart';
import '../theme/app_theme.dart';

import 'post_image.dart';
import 'fact_chip.dart';

Future<void> toggleBookmark(WidgetRef ref, Post post) async {
  final metrics = ref.read(metricsProvider);
  final added = await ref.read(favoritesProvider.notifier).toggle(post.id);
  metrics.registerFavorite(post.id, added ? 1 : -1);
  AppAnalytics.event(added ? 'favorite_added' : 'favorite_removed', {
    'content_type': post.type,
  });
}

class PostCard extends ConsumerWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.onTap,
    this.agenda = false,
    this.typeTitle,
  });
  final Post post;
  final bool agenda;
  final VoidCallback onTap;
  final String? typeTitle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final saved = ref.watch(
      favoritesProvider.select((ids) => ids.contains(post.id)),
    );
    final title = typeTitle ?? Catalogs.postTypeTitle(post.type);
    final start = post.startDate;
    final meta = agenda && !post.isCareer && start != null
        ? (start.hour == 0 && start.minute == 0 ? title : timeOf(start))
        : post.isCareer || post.startDate == null
        ? title
        : dateWithTime(post.startDate!);
    final venue = post.campuses.isNotEmpty && post.format != 'online'
        ? Catalogs.campusTitle(post.campuses.first)
        : Catalogs.formats[post.format];
    final urgent = urgencyLabel(post.deadline);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!agenda || MediaQuery.sizeOf(context).width >= 365)
              PostCover(
                post: post,
                size: agenda
                    ? 46
                    : MediaQuery.sizeOf(context).width < 355
                    ? 62
                    : 78,
                wide: !agenda,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meta,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: post.isCareer
                          ? (c.brightness == Brightness.dark
                                ? const Color(0xff70decc)
                                : const Color(0xff10746f))
                          : c.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    post.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      height: 1.19,
                      letterSpacing: -.45,
                    ),
                  ),
                  if (!agenda && post.authorLabel?.isNotEmpty == true)
                    Text(
                      post.authorLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (venue != null)
                        FactChip(
                          venue,
                          icon: post.format == 'online'
                              ? Icons.language_rounded
                              : Icons.place_outlined,
                        ),
                      if (urgent != null)
                        FactChip(
                          urgent,
                          icon: Icons.bolt_rounded,
                          color: AppColors.warning,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: saved ? 'Убрать из закладок' : 'В закладки',
              onPressed: () => toggleBookmark(ref, post),
              icon: saved
                  ? Icon(Icons.bookmark_rounded, color: c.primary)
                  : campusIcon('bookmark', c.onSurfaceVariant, size: 21),
            ),
          ],
        ),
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
