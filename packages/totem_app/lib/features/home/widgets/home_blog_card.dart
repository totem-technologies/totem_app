import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/widgets/totem_image.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../../blog/widgets/badge.dart';

/// Compact blog card for the home screen, matching the Figma Blogs section design.
/// Shows header image with read-time badge, title, description, author/date, and Read More.
class HomeBlogCard extends StatelessWidget {
  const HomeBlogCard({required this.data, super.key});

  final BlogPostListSchema data;

  static const _borderRadius = 16.0;
  static const _tabletCardHeight = 220.0;
  static const _tabletImageWidth = 300.0;

  @override
  Widget build(BuildContext context) {
    final slug = data.slug.value;
    if (slug == null || slug.isEmpty) return const SizedBox.shrink();

    return Semantics(
      button: true,
      label: 'Blog: ${data.title}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_borderRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_borderRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push(RouteNames.blogPost(slug)),
            borderRadius: BorderRadius.circular(_borderRadius),
            child: Builder(
              builder: (context) {
                final isTablet = !ViewportResolver.getViewportKind(
                  context,
                ).isSmall;
                final details = Padding(
                  padding: const EdgeInsetsDirectional.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.slate,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if ((data.subtitle.value ?? '').isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          data.subtitle.value!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.slate.withValues(alpha: 0.7),
                            height: 1.4,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: _AuthorRow(
                              authorName:
                                  data.author.value?.name.value ?? 'Keeper',
                              author: data.author.value,
                              publishedDate: data.datePublished,
                            ),
                          ),
                          const SizedBox(width: 12),
                          _ReadMoreButton(
                            onPressed: () =>
                                context.push(RouteNames.blogPost(slug)),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

                if (isTablet) {
                  // Tablets: image beside the text, so the image does not
                  // stretch across the full tablet width.
                  return SizedBox(
                    height: _tabletCardHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: _tabletImageWidth,
                          child: _BlogImage(
                            imageUrl: data.headerImageUrl.value,
                            readTime: data.readTimeOrDefault,
                            height: _tabletCardHeight,
                          ),
                        ),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: details,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _BlogImage(
                      imageUrl: data.headerImageUrl.value,
                      readTime: data.readTimeOrDefault,
                      height: 200,
                    ),
                    details,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Top image with optional "X min read" badge overlay (Figma: dark pill, top-left).
class _BlogImage extends StatelessWidget {
  const _BlogImage({
    required this.imageUrl,
    required this.readTime,
    required this.height,
  });

  final String? imageUrl;
  final int readTime;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TotemImage(
            imageUrl: imageUrl,
            loadingPlaceholder: ColoredBox(
              color: Colors.grey.shade200,
              child: const Center(child: CircularProgressIndicator.adaptive()),
            ),
            errorWidget: const ColoredBox(
              color: AppTheme.cream,
              child: Center(
                child: TotemIcon(
                  TotemIcons.blog,
                  size: 48,
                  color: AppTheme.gray,
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: 12,
            start: 12,
            child: BlogPostCardBadge(text: '$readTime min read'),
          ),
        ],
      ),
    );
  }
}

/// Author avatar, name, and date (Figma: left side of bottom row).
class _AuthorRow extends StatelessWidget {
  const _AuthorRow({
    required this.authorName,
    required this.author,
    required this.publishedDate,
  });

  final String authorName;
  final PublicUserSchema? author;
  final DateTime? publishedDate;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        UserAvatar.fromUserSchema(author, radius: 18, borderWidth: 0),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                authorName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.slate,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (publishedDate != null) ...[
                const SizedBox(height: 2),
                Text(
                  DateFormat.yMMMd('en_US').format(publishedDate!),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: AppTheme.slate.withValues(alpha: 0.6),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Pill-shaped "Read More" button (Figma: light purple bg, white text + chevron).
class _ReadMoreButton extends StatelessWidget {
  const _ReadMoreButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.mauve,
        foregroundColor: AppTheme.white,
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Read More',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          SizedBox(width: 6),
          TotemIcon(TotemIcons.arrowForward, size: 12),
        ],
      ),
    );
  }
}
