import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/shared/date.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/totem_image.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

/// Discovery card for a single upcoming session.
///
/// Tablet grids size tiles with `SpacesDiscoveryView.tabletCardHeightFor`
/// (146px base text block height), so update that constant if this card's
/// content height changes.
class SessionCard extends StatelessWidget {
  const SessionCard({required this.data, this.onTap, this.image, super.key});

  final UpcomingSessionData data;
  final VoidCallback? onTap;
  final ImageProvider? image;

  static const _borderRadius = 16.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Session: ${data.sessionTitle}',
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
            onTap: onTap ?? () => _navigateToSession(context),
            borderRadius: BorderRadius.circular(_borderRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _SessionImage(
                  imageUrl: data.imageUrl,
                  image: image,
                  height: 160,
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SessionMetadata(
                        time: data.start,
                        seatsLeft: data.seatsLeft,
                        isAttending: data.attending,
                      ),
                      const SizedBox(height: 8),
                      _SessionSpaceTitle(title: data.spaceTitle),
                      const SizedBox(height: 4),
                      _SessionTitle(title: data.sessionTitle),
                      const SizedBox(height: 10),
                      _SessionFacilitator(author: data.author),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _navigateToSession(BuildContext context) {
    context.push(RouteNames.spaceSession(data.spaceSlug, data.sessionSlug));
  }
}

class _SessionImage extends StatelessWidget {
  const _SessionImage({
    required this.imageUrl,
    required this.height,
    this.image,
  });

  final String? imageUrl;
  final ImageProvider? image;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height),
        child: TotemImage(imageUrl: imageUrl, image: image),
      ),
    );
  }
}

class _SessionMetadata extends StatelessWidget {
  const _SessionMetadata({
    required this.time,
    required this.seatsLeft,
    required this.isAttending,
  });

  final DateTime time;
  final int seatsLeft;
  final bool isAttending;

  static final _textStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppTheme.slate.withValues(alpha: 0.8),
  );

  static final Color _iconColor = AppTheme.slate.withValues(alpha: 0.7);

  String get _availabilityText {
    if (isAttending) return 'Attending';
    if (seatsLeft == 0) return 'Full';
    return '$seatsLeft seats left';
  }

  @override
  Widget build(BuildContext context) {
    final formattedTime = formatTimeOnly(time);
    final formattedPeriod = formatTimePeriod(time);

    return Row(
      children: [
        TotemIcon(TotemIcons.clockCircle, size: 14, color: _iconColor),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '$formattedTime $formattedPeriod',
            style: _textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 16),
        if (isAttending)
          TotemIcon(TotemIcons.checkmark, size: 14, color: _iconColor)
        else
          TotemIcon(TotemIcons.seats, size: 14, color: _iconColor),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            _availabilityText,
            style: _textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _SessionSpaceTitle extends StatelessWidget {
  const _SessionSpaceTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: AppTheme.slate.withValues(alpha: 0.6),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _SessionTitle extends StatelessWidget {
  const _SessionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppTheme.slate,
        height: 1.3,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _SessionFacilitator extends StatelessWidget {
  const _SessionFacilitator({required this.author});

  final PublicUserSchema author;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        UserAvatar.fromUserSchema(author, radius: 14, borderWidth: 0),
        const SizedBox(width: 6),
        Text(
          'with ',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w400,
            color: AppTheme.slate.withValues(alpha: 0.7),
          ),
        ),
        Expanded(
          child: Text(
            author.name.value ?? '',
            style: const TextStyle(
              fontSize: 12,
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
