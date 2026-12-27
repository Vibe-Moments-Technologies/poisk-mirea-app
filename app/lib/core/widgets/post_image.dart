import 'package:flutter/material.dart';

import '../../data/app_http_client.dart';
import '../../data/crash_reporting.dart';
import '../../data/models.dart';
import 'campus.dart';

class PostCover extends StatelessWidget {
  const PostCover({
    super.key,
    required this.post,
    required this.size,
    this.wide = false,
  });
  final Post post;
  final double size;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final url = post.photos.firstOrNull;
    final art = campusArt(artFor(post), fit: BoxFit.cover);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: wide && url != null ? size * 1.25 : size,
        height: size,
        child: url == null
            ? art
            : AppNetworkImage(
                url: url,
                fit: BoxFit.cover,
                placeholder: art,
                errorWidget: Builder(
                  builder: (_) {
                    CrashReporting.report(
                      Exception('PostCover: failed to load $url'),
                      StackTrace.current,
                      context: 'post_cover_load:$url',
                    );
                    return art;
                  },
                ),
              ),
      ),
    );
  }
}
