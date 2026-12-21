import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/keeper/screens/meet_user_card.dart';
import 'package:totem_core/features/keeper/widget/keeper_spaces.dart';
import 'package:totem_core/shared/html.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/routing.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/circle_icon_button.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/totem_image.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../repositories/blog_repository.dart';

class BlogScreen extends ConsumerStatefulWidget {
  const BlogScreen({required this.slug, super.key});

  final String slug;

  @override
  ConsumerState<BlogScreen> createState() => _BlogScreenState();
}

class _BlogScreenState extends ConsumerState<BlogScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final blogRef = ref.watch(blogPostProvider(widget.slug));
    ref.sentryReportFullyDisplayed(blogPostProvider(widget.slug));

    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: SafeArea(
        child: blogRef.when(
          data: (blog) {
            final author = blog.author.value;
            final authorSlug = author?.slug.value;
            final authorSpacesText =
                'Spaces by ${author?.name.value ?? 'this Author'}';
            final screenWidth = MediaQuery.widthOf(context);
            final pixelRatio = MediaQuery.devicePixelRatioOf(context);

            return NestedScrollView(
              headerSliverBuilder: (context, scrolled) {
                return [
                  SliverAppBar(
                    pinned: true,
                    elevation: 0,
                    automaticallyImplyLeading: false,
                    backgroundColor: AppTheme.cream,
                    leading: CircleIconButton(
                      margin: const EdgeInsetsDirectional.only(start: 20),
                      icon: TotemIcons.arrowBack,
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onPressed: () => TotemRouter.instance.popOrHome(context),
                    ),
                    leadingWidth: 50,
                    actionsPadding: const EdgeInsetsDirectional.only(end: 20),
                    actions: [
                      CircleIconButton(
                        icon: TotemIcons.share,
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).shareButtonLabel,
                        onPressed: () async {
                          final box = context.findRenderObject() as RenderBox?;
                          await SharePlus.instance.share(
                            ShareParams(
                              uri: Uri.parse(AppConfig.instance.apiUrl)
                                  .resolve('/blog/${blog.slug.value ?? ''}')
                                  .resolve('?utm_source=app&utm_medium=share'),
                              sharePositionOrigin: box != null
                                  ? box.localToGlobal(Offset.zero) & box.size
                                  : null,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ];
              },
              body: SafeArea(
                top: false,
                child: RefreshIndicator.adaptive(
                  onRefresh: () =>
                      ref.refresh(blogPostProvider(widget.slug).future),
                  child: SelectionArea(
                    contextMenuBuilder: (context, selectableRegionState) {
                      try {
                        return AdaptiveTextSelectionToolbar.selectableRegion(
                          selectableRegionState: selectableRegionState,
                        );
                        // Flutter throws a TypeError when the context menu
                        // tries to position on content that has been scrolled
                        // out of view. We catch it to avoid a crash.
                        // ignore: avoid_catching_errors
                      } on TypeError {
                        return const SizedBox.shrink();
                      }
                    },
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth:
                              ViewportResolver.getViewportKind(context).isSmall
                              ? double.infinity
                              : 720,
                        ),
                        child: ListView(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 20,
                          ),
                          children: [
                            const SizedBox(height: 20),
                            Text(
                              blog.title,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 20),
                            SelectionContainer.disabled(
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    backgroundColor: Colors.white,
                                    child: UserAvatar.fromUserSchema(
                                      blog.author.value,
                                      radius: 15,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          author?.name.value ??
                                              'Unknown Author',
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        if (blog.datePublished != null)
                                          Text(
                                            DateFormat(
                                              'MMM d, yyyy',
                                            ).format(blog.datePublished!),
                                            style: theme.textTheme.bodyMedium,
                                          ),
                                      ],
                                    ),
                                  ),
                                  Chip(
                                    label: Text('${blog.readTime} min read'),
                                    backgroundColor: Colors.grey.shade200,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (blog.headerImageUrl.value != null)
                              SelectionContainer.disabled(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: TotemImage(
                                    imageUrl: blog.headerImageUrl.value,
                                    memCacheWidth:
                                        ((screenWidth - 40) * pixelRatio)
                                            .round(),
                                  ),
                                ),
                              ),
                            Html(
                              data: blog.contentHtml.value,
                              onLinkTap: (url, _, _) async {
                                RoutingUtils.handleLinkTap(context, url);
                              },
                              onAnchorTap: (url, _, _) async {
                                RoutingUtils.handleLinkTap(context, url);
                              },
                              style: AppTheme.htmlStyle,
                              extensions: [TotemImageHtmlExtension()],
                            ),
                            if (author != null && authorSlug != null)
                              SelectionContainer.disabled(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding:
                                          const EdgeInsetsDirectional.symmetric(
                                            vertical: 20,
                                          ),
                                      child: Text(
                                        'Meet the author',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                    MeetKeeperCard(
                                      user: author,
                                      margin: EdgeInsetsDirectional.zero,
                                    ),
                                    const SizedBox(height: 20),
                                    KeeperSpaces(
                                      title: authorSpacesText,
                                      keeperSlug: authorSlug,
                                      horizontalPadding:
                                          EdgeInsetsDirectional.zero,
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
          error: (error, _) => ErrorScreen(error: error, showHomeButton: true),
          loading: () => const LoadingIndicator(),
        ),
      ),
    );
  }
}
