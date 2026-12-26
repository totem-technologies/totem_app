import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/features/home/widgets/home_blog_card.dart';
import 'package:totem_core/features/home/widgets/next_session_card.dart';
import 'package:totem_core/features/home/widgets/welcome_card.dart';
import 'package:totem_core/shared/widgets/upcoming_session_card.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

/// Pure data-in view for the Home screen.
///
/// Rendered by both the production Home screen and Widgetbook stories.
class HomeView extends StatelessWidget {
  const HomeView({
    required this.upcomingSessions,
    this.isNewUser = false,
    this.nextSession,
    this.blogPost,
    this.onViewAllMySessions,
    this.onViewAllUpcoming,
    this.onViewAllBlogs,
    this.onWelcomeTap,
    this.onSessionTap,
    this.onBlogTap,
    this.upcomingCardBuilder,
    this.imageResolver,
    super.key,
  });

  final bool isNewUser;
  final UpcomingSessionData? nextSession;
  final List<UpcomingSessionData> upcomingSessions;
  final BlogPostListSchema? blogPost;
  final VoidCallback? onViewAllMySessions;
  final VoidCallback? onViewAllUpcoming;
  final VoidCallback? onViewAllBlogs;
  final VoidCallback? onWelcomeTap;
  final ValueChanged<UpcomingSessionData>? onSessionTap;
  final VoidCallback? onBlogTap;

  /// Optional builder for upcoming session cards. Defaults to pure
  /// [UpcomingSessionCardView] so stories and tests work without providers.
  final Widget Function(BuildContext context, UpcomingSessionData data)?
  upcomingCardBuilder;

  /// Optional resolver mapping an image URL/key to a bundled [ImageProvider].
  final ImageProvider? Function(String? imageUrl)? imageResolver;

  /// Base vertical padding (20px) stays fixed; the text/content portion
  /// (120px at 1.0x) scales with the system text scale so large accessibility
  /// fonts do not overflow the grid tiles.
  static double upcomingGridMainAxisExtent(BuildContext context) {
    return 20 + MediaQuery.textScalerOf(context).scale(120);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTablet = context.isTabletLayout;
    final sessionLimit = isTablet ? 10 : 5;
    final visibleUpcoming = upcomingSessions.take(sessionLimit).toList();

    return CustomScrollView(
      slivers: [
        if (isNewUser) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: WelcomeCard(onTap: onWelcomeTap),
            ),
          ),
        ] else if (nextSession != null) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 20,
                end: 20,
                top: 16,
                bottom: 16,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Your next session',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _ViewAllButton(onPressed: onViewAllMySessions),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: NextSessionCard.fromData(
                data: nextSession!,
                image: imageResolver?.call(nextSession!.imageUrl),
                onTap: onSessionTap != null
                    ? () => onSessionTap!(nextSession!)
                    : null,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
        if (visibleUpcoming.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 20,
                end: 20,
                top: 8,
                bottom: 16,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Upcoming Sessions',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _ViewAllButton(onPressed: onViewAllUpcoming),
                ],
              ),
            ),
          ),
          if (isTablet)
            SliverPadding(
              padding: const EdgeInsetsDirectional.only(
                start: 16,
                end: 16,
                bottom: 16,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 420,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 16,
                  mainAxisExtent: upcomingGridMainAxisExtent(context),
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  return _buildUpcomingCard(context, visibleUpcoming[index]);
                }, childCount: visibleUpcoming.length),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsetsDirectional.only(
                start: 16,
                end: 16,
                bottom: 16,
              ),
              sliver: SliverList.separated(
                itemCount: visibleUpcoming.length,
                itemBuilder: (context, index) {
                  return _buildUpcomingCard(context, visibleUpcoming[index]);
                },
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 20),
              ),
            ),
        ],
        if (blogPost != null)
          SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 20,
                    end: 20,
                    top: 24,
                    bottom: 16,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Blogs',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      _ViewAllButton(onPressed: onViewAllBlogs),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 16,
                    end: 16,
                    bottom: 16,
                  ),
                  child: HomeBlogCard(
                    data: blogPost!,
                    onTap: onBlogTap,
                    image: imageResolver?.call(blogPost!.headerImageUrl.value),
                  ),
                ),
              ),
            ],
          ),
        const SliverSafeArea(top: false, sliver: SliverToBoxAdapter()),
      ],
    );
  }

  Widget _buildUpcomingCard(BuildContext context, UpcomingSessionData data) {
    if (upcomingCardBuilder != null) {
      return upcomingCardBuilder!(context, data);
    }
    return UpcomingSessionCardView(
      data: data,
      isAttending: data.attending,
      image: imageResolver?.call(data.imageUrl),
      onTap: onSessionTap != null ? () => onSessionTap!(data) : null,
    );
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsetsDirectional.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'View All',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.gray,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Icon(Icons.chevron_right, size: 18, color: AppTheme.gray),
        ],
      ),
    );
  }
}
