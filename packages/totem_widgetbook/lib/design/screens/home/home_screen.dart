import 'dart:ui';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/assets.dart';
import 'package:totem_core/shared/date.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/session_metadata.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../catalog_sessions_data.dart';
import '../catalog_tab_shell.dart';

/// Catalog-only copy of the production Home screen
/// (packages/totem_app/lib/features/home/screens/home_screen.dart), kept as
/// kept 1:1 with production. Layout, spacing and breakpoints match the app,
/// using ViewportResolver so landscape phones keep the phone layout.
class ProductionHomeScreen extends StatelessWidget {
  const ProductionHomeScreen({
    this.newUser = false,
    this.nextSession,
    required this.upcomingSessions,
    this.blogPost,
    super.key,
  });

  /// New members (no circles and no next session) see the welcome card.
  final bool newUser;
  final CatalogSession? nextSession;
  final List<CatalogSession> upcomingSessions;
  final CatalogBlogPost? blogPost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = nextSession;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            if (newUser) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: 16,
                    end: 16,
                    top: 16,
                    bottom: 16,
                  ),
                  child: ProductionWelcomeCard(),
                ),
              ),
            ] else if (next != null) ...[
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
                      const _ViewAllButton(),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 16,
                  ),
                  child: ProductionNextSessionCard(session: next),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
            if (upcomingSessions.isNotEmpty) ...[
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
                      const _ViewAllButton(),
                    ],
                  ),
                ),
              ),
              Builder(
                builder: (context) {
                  final isTablet = !ViewportResolver.getViewportKind(
                    context,
                  ).isSmall;
                  final sessionLimit = isTablet ? 10 : 5;
                  final sessions = upcomingSessions.take(sessionLimit).toList();

                  if (isTablet) {
                    return SliverPadding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 16,
                        end: 16,
                        bottom: 16,
                      ),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 420,
                              mainAxisSpacing: 20,
                              crossAxisSpacing: 16,
                              mainAxisExtent: 140,
                            ),
                        delegate: SliverChildBuilderDelegate((context, index) {
                          return ProductionUpcomingSessionCard(
                            data: sessions[index],
                          );
                        }, childCount: sessions.length),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      end: 16,
                      bottom: 16,
                    ),
                    sliver: SliverList.separated(
                      itemCount: sessions.length,
                      itemBuilder: (context, index) {
                        return ProductionUpcomingSessionCard(
                          data: sessions[index],
                        );
                      },
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 20),
                    ),
                  );
                },
              ),
            ],
            if (blogPost case final post?) _BlogSection(post: post),
            const SliverSafeArea(top: false, sliver: SliverToBoxAdapter()),
          ],
        ),
      ),
    );
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton();

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () {},
      style: TextButton.styleFrom(
        padding: EdgeInsetsDirectional.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'View All',
            style: TextStyle(color: AppTheme.gray, fontWeight: FontWeight.w500),
          ),
          Icon(Icons.chevron_right, size: 18, color: AppTheme.gray),
        ],
      ),
    );
  }
}

/// Renders the Blogs section slivers when blog posts are available.
class _BlogSection extends StatelessWidget {
  const _BlogSection({required this.post});

  final CatalogBlogPost post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SliverMainAxisGroup(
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
                const _ViewAllButton(),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: ProductionHomeBlogCard(data: post),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }
}

/// Copy of NextSessionCard
/// (packages/totem_app/lib/features/home/widgets/next_session_card.dart).
/// The image keeps the full card width at 16:9 on every screen size.
class ProductionNextSessionCard extends StatelessWidget {
  const ProductionNextSessionCard({required this.session, super.key});

  final CatalogSession session;

  static const double _borderRadius = 20;
  static const double _imageAspectRatio = 16 / 9;

  /// Tablet cards keep the image at a fixed height instead of 16:9 of the
  /// full width, so the card and the sessions below it fit on screen.
  static const double _tabletImageHeight = 280;
  static const double _tabletLandscapeHeight = 280;
  static const int _tabletLandscapeImageFlex = 45;
  static const int _tabletLandscapeDetailsFlex = 55;

  @override
  Widget build(BuildContext context) {
    final formattedDate = formatShortDate(session.start);
    final formattedTime = formatTimeOnly(session.start);
    final formattedTimePeriod = formatTimePeriod(session.start);

    final viewportKind = ViewportResolver.getViewportKind(context);
    final isTablet = !viewportKind.isSmall;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    final details = Padding(
      padding: const EdgeInsetsDirectional.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildMetadataRow(
            formattedDate: formattedDate,
            formattedTime: formattedTime,
            formattedTimePeriod: formattedTimePeriod,
          ),
          const SizedBox(height: 12),
          _buildSpaceTitle(),
          const SizedBox(height: 4),
          _buildSessionTitle(),
          const SizedBox(height: 12),
          _buildAuthorRow(),
        ],
      ),
    );

    final Widget content;
    if (isTablet && isLandscape) {
      // Wide tablets: image beside the details.
      content = SizedBox(
        height: _tabletLandscapeHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: _tabletLandscapeImageFlex,
              child: CatalogPhoto(session.photo),
            ),
            Expanded(
              flex: _tabletLandscapeDetailsFlex,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: details,
              ),
            ),
          ],
        ),
      );
    } else if (isTablet) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: _tabletImageHeight,
            width: double.infinity,
            child: CatalogPhoto(session.photo),
          ),
          details,
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: _imageAspectRatio,
            child: CatalogPhoto(session.photo),
          ),
          details,
        ],
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_borderRadius),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_borderRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: () {}, child: content),
      ),
    );
  }

  Widget _buildMetadataRow({
    required String formattedDate,
    required String formattedTime,
    required String formattedTimePeriod,
  }) {
    const iconSize = 16.0;
    const spacing = 4.0;
    const textStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppTheme.slate,
    );
    const periodStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: AppTheme.gray,
    );

    return Row(
      children: [
        Flexible(
          child: SessionMetadataItem(
            icon: TotemIcons.calendar,
            text: formattedDate,
            iconSize: iconSize,
            spacing: spacing,
            textStyle: textStyle,
            ellipsize: true,
          ),
        ),
        const SizedBox(width: 24),
        Flexible(
          child: SessionTimeMetadata(
            time: formattedTime,
            period: formattedTimePeriod,
            iconSize: iconSize,
            iconSpacing: spacing,
            periodSpacing: spacing,
            timeStyle: textStyle,
            periodStyle: periodStyle,
            ellipsize: true,
          ),
        ),
        const SizedBox(width: 24),
        if (session.attending)
          const Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TotemIcon(
                  TotemIcons.checkmark,
                  size: iconSize,
                  color: AppTheme.gray,
                ),
                SizedBox(width: spacing),
                Flexible(
                  child: Text(
                    'Attending',
                    style: textStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          )
        else
          Flexible(
            child: SessionSeatsMetadata(
              seatsLeft: session.seatsLeft,
              iconSize: iconSize,
              iconSpacing: spacing,
              labelSpacing: spacing,
              countStyle: textStyle,
              labelStyle: periodStyle,
              ellipsize: true,
            ),
          ),
      ],
    );
  }

  Widget _buildSpaceTitle() {
    return Text(
      session.spaceTitle,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppTheme.slate.withValues(alpha: 0.7),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildSessionTitle() {
    return Text(
      session.sessionTitle,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppTheme.slate,
        height: 1.3,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildAuthorRow() {
    return Row(
      children: [
        UserAvatar.custom(radius: 16, borderWidth: 0, seed: session.keeperName),
        const SizedBox(width: 8),
        const Text(
          'with',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AppTheme.slate,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            session.keeperName,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.slate,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Copy of UpcomingSessionCard
/// (packages/totem_core/lib/shared/widgets/upcoming_session_card.dart).
class ProductionUpcomingSessionCard extends StatelessWidget {
  const ProductionUpcomingSessionCard({required this.data, super.key});

  final CatalogSession data;

  static const double _imageWidth = 130;
  static const double _borderRadius = 20;
  static const double _contentPadding = 10;

  @override
  Widget build(BuildContext context) {
    final formattedDate = formatShortDate(data.start);
    final formattedTime = formatTimeOnly(data.start);
    final formattedTimePeriod = formatTimePeriod(data.start);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_borderRadius),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_borderRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {},
          child: IntrinsicHeight(
            child: Row(
              children: [
                SizedBox(
                  width: _imageWidth,
                  height: double.infinity,
                  child: CatalogPhoto(data.photo),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(_contentPadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: SessionMetadataItem(
                                icon: TotemIcons.calendar,
                                text: formattedDate,
                                textStyle: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.slate,
                                ),
                                ellipsize: true,
                              ),
                            ),
                            Flexible(
                              child: SessionTimeMetadata(
                                time: formattedTime,
                                period: formattedTimePeriod,
                                ellipsize: true,
                              ),
                            ),
                            Flexible(
                              child: SessionSeatsMetadata(
                                seatsLeft: data.seatsLeft,
                                ellipsize: true,
                              ),
                            ),
                          ],
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 20),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              data.category.isNotEmpty
                                  ? data.category
                                  : data.spaceTitle,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.slate.withValues(alpha: 0.7),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 38),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              data.sessionTitle,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.slate,
                                height: 1.2,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            UserAvatar.custom(
                              radius: 14.12,
                              borderWidth: 0,
                              seed: data.keeperName,
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'with ',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w400,
                                color: AppTheme.slate,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                data.keeperName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.slate,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            _AttendButton(attending: data.attending),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AttendButton extends StatelessWidget {
  const _AttendButton({required this.attending});

  final bool attending;

  @override
  Widget build(BuildContext context) {
    if (attending) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.mauve,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TotemIcon(TotemIcons.checkmark, size: 14, color: Colors.white),
              SizedBox(width: 4),
              Text(
                'Attending',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.mauve),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsetsDirectional.symmetric(horizontal: 15, vertical: 5),
        child: Text(
          'Attend',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppTheme.mauve,
          ),
        ),
      ),
    );
  }
}

/// Copy of WelcomeCard
/// (packages/totem_app/lib/features/home/widgets/welcome_card.dart).
class ProductionWelcomeCard extends StatelessWidget {
  const ProductionWelcomeCard({super.key});

  static const double _borderRadius = 20;
  static const double _aspectRatio = 1;
  static const double _tabletMaxWidth = 400;

  @override
  Widget build(BuildContext context) {
    final isTablet = !ViewportResolver.getViewportKind(context).isSmall;

    Widget card = AspectRatio(
      aspectRatio: _aspectRatio,
      child: Material(
        borderRadius: BorderRadius.circular(_borderRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {},
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                TotemImageAssets.welcomeCardImage,
                fit: BoxFit.cover,
                package: 'totem_core',
              ),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.topCenter,
                    end: AlignmentDirectional.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Color.fromRGBO(0, 0, 0, 0.3),
                      Color.fromRGBO(0, 0, 0, 0.5),
                    ],
                    stops: [0.0, 0.4, 0.7, 1.0],
                  ),
                ),
              ),
              PositionedDirectional(
                start: 20,
                end: 20,
                bottom: isTablet ? 16 : 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Welcome to Totem! Get started by signing up for your '
                      'first session. Below are the next upcoming sessions, '
                      'or use the Sessions tab to see everything.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: isTablet ? 14 : 16,
                        fontWeight: FontWeight.w500,
                        fontStyle: FontStyle.italic,
                        color: Colors.white,
                        height: 1.4,
                        shadows: const [
                          Shadow(
                            offset: Offset(0, 1),
                            blurRadius: 4,
                            color: Color.fromRGBO(0, 0, 0, 0.5),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: isTablet ? 12 : 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (isTablet) {
      card = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _tabletMaxWidth),
          child: card,
        ),
      );
    }

    return card;
  }
}

/// Copy of HomeBlogCard
/// (packages/totem_app/lib/features/home/widgets/home_blog_card.dart).
class ProductionHomeBlogCard extends StatelessWidget {
  const ProductionHomeBlogCard({required this.data, super.key});

  final CatalogBlogPost data;

  static const _borderRadius = 16.0;
  static const _tabletCardHeight = 220.0;
  static const _tabletImageWidth = 300.0;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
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
          onTap: () {},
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
                    if (data.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        data.subtitle,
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
                          child: Row(
                            children: [
                              UserAvatar.custom(
                                radius: 18,
                                borderWidth: 0,
                                seed: data.authorName,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      data.authorName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.slate,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      DateFormat.yMMMd(
                                        'en_US',
                                      ).format(data.published),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                        color: AppTheme.slate.withValues(
                                          alpha: 0.6,
                                        ),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: () {},
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.mauve,
                            foregroundColor: AppTheme.white,
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Read More',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              SizedBox(width: 6),
                              TotemIcon(TotemIcons.arrowForward, size: 12),
                            ],
                          ),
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
                        child: SizedBox(
                          height: _tabletCardHeight,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CatalogPhoto(data.photo),
                              PositionedDirectional(
                                top: 12,
                                start: 12,
                                child: _BlogBadge(
                                  text: '${data.readTime} min read',
                                ),
                              ),
                            ],
                          ),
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
                  SizedBox(
                    height: 200,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CatalogPhoto(data.photo),
                        PositionedDirectional(
                          top: 12,
                          start: 12,
                          child: _BlogBadge(text: '${data.readTime} min read'),
                        ),
                      ],
                    ),
                  ),
                  details,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Copy of BlogPostCardBadge
/// (packages/totem_app/lib/features/blog/widgets/badge.dart). The source uses
/// Color(0xff262F37), which is AppTheme.slate.
class _BlogBadge extends StatelessWidget {
  const _BlogBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 10,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: AppTheme.slate.withValues(alpha: .3),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: .2),
              width: 0.5,
            ),
          ),
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
