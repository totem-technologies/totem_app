import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/home/widgets/home_blog_card.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/empty_indicator.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../repositories/blog_repository.dart';
import '../widgets/featured_blog_post.dart';

class BlogListScreen extends ConsumerWidget {
  const BlogListScreen({super.key});

  static const _tabletMaxWidth = 800.0;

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
              final horizontalInset = context.isTabletLayout
                  ? math.max(0.0, (constraints.maxWidth - _tabletMaxWidth) / 2)
                  : 0.0;
              return CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: horizontalInset,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: FeaturedBlogPost.fromBlogPostSchema(
                        data.items.first,
                      ),
                    ),
                  ),
                  SliverSafeArea(
                    top: false,
                    sliver: SliverPadding(
                      padding: EdgeInsetsDirectional.only(
                        start: horizontalInset,
                        end: horizontalInset,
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
