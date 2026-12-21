import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/date.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/widgets/session_metadata.dart';
import 'package:totem_core/shared/widgets/totem_image.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

/// A card widget displaying the user's next session with vertical layout.
class NextSessionCard extends StatelessWidget {
  const NextSessionCard({required this.session, super.key, this.onTap});

  final SessionDetailSchema session;
  final VoidCallback? onTap;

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

    final semanticLabel = [
      session.title,
      formattedDate,
      '$formattedTime $formattedTimePeriod',
      if (session.attending) 'Attending' else '${session.seatsLeft} seats left',
      'with ${session.space.author.name.value ?? ''}',
    ].join(', ');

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
              child: TotemImage(imageUrl: session.space.imageLink),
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
            child: TotemImage(imageUrl: session.space.imageLink),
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
            child: TotemImage(imageUrl: session.space.imageLink),
          ),
          details,
        ],
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_borderRadius),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_borderRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap ?? () => _navigateToSession(context),
            child: content,
          ),
        ),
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
      session.space.title,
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
      session.title,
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
        UserAvatar.fromUserSchema(
          session.space.author,
          radius: 16,
          borderWidth: 0,
        ),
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
            session.space.author.name.value ?? '',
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

  void _navigateToSession(BuildContext context) {
    context.push(RouteNames.spaceSession(session.space.slug, session.slug));
  }
}
