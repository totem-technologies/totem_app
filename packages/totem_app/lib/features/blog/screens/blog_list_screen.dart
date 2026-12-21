import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/empty_indicator.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../../home/widgets/home_blog_card.dart';
import '../repositories/blog_repository.dart';
import '../widgets/featured_blog_post.dart';

class BlogListScreen extends ConsumerWidget {
  const BlogListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blogs = ref.watch(listBlogPostsProvider);
    ref.sentryReportFullyDisplayed(listBlogPostsProvider);
    return RefreshIndicator.adaptive(
      onRefresh: () => ref.refresh(listBlogPostsProvider.future),
      child: blogs.when(
        data: (data) {
          if (data.items.isEmpty) {
            return EmptyIndicator(
              icon: TotemIcons.blog,
              text: 'No blog posts available yet',
              onRetry: () => ref.refresh(listBlogPostsProvider.future),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: ViewportResolver.getViewportKind(context).isSmall
                        ? double.infinity
                        : 800,
                  ),
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: FeaturedBlogPost.fromBlogPostSchema(
                          data.items.first,
                        ),
                      ),
                      SliverSafeArea(
                        top: false,
                        sliver: SliverPadding(
                          padding: const EdgeInsetsDirectional.only(
                            top: 20,
                            bottom: 20,
                          ),
                          sliver: SliverList.builder(
                            itemCount: data.items.length - 1,
                            itemBuilder: (context, index) => Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 20,
                                end: 20,
                                bottom: 16,
                              ),
                              child: HomeBlogCard(data: data.items[index + 1]),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        error: (error, _) => ErrorScreen(
          error: error,
          showHomeButton: false,
          onRetry: () => ref.refresh(listBlogPostsProvider.future),
        ),
        loading: () => const LoadingIndicator(),
      ),
    );
  }
}
