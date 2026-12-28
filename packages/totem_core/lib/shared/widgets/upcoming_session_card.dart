import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/date.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/notifications.dart';
import 'package:totem_core/shared/widgets/session_metadata.dart';
import 'package:totem_core/shared/widgets/totem_image.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

/// Pure presentational view for an upcoming session card.
///
/// Tablet grids size tiles with `HomeView.upcomingGridMainAxisExtent`
/// (120px base content height), so update that constant if this card's
/// content height changes.
class UpcomingSessionCardView extends StatelessWidget {
  const UpcomingSessionCardView({
    required this.data,
    required this.isAttending,
    this.isLoading = false,
    this.onTap,
    this.onAttendTap,
    this.image,
    super.key,
  });

  final UpcomingSessionData data;
  final bool isAttending;
  final bool isLoading;
  final VoidCallback? onTap;
  final VoidCallback? onAttendTap;
  final ImageProvider? image;

  static const double _imageWidth = 130;
  static const double _borderRadius = 20;
  static const double _contentPadding = 10;

  @override
  Widget build(BuildContext context) {
    final formattedDate = formatShortDate(data.start);
    final formattedTime = formatTimeOnly(data.start);
    final formattedTimePeriod = formatTimePeriod(data.start);

    final semanticLabel = [
      data.sessionTitle,
      formattedDate,
      '$formattedTime $formattedTimePeriod',
      '${data.seatsLeft} seats left',
      'with ${data.author.name.value ?? ''}',
      if (isAttending) 'Attending' else 'Not attending',
    ].join(', ');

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
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The image is positioned so its intrinsic size (e.g. a
                  // portrait photo) does not feed into IntrinsicHeight; the
                  // text column decides the card height and the image fills it.
                  SizedBox(
                    width: _imageWidth,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: TotemImage(
                            imageUrl: data.imageUrl,
                            image: image,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(_contentPadding),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildMetadataRow(
                            formattedDate: formattedDate,
                            formattedTime: formattedTime,
                            formattedTimePeriod: formattedTimePeriod,
                          ),
                          _buildSpaceName(),
                          _buildSessionTitle(),
                          _buildKeeperRow(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
    return Row(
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
    );
  }

  Widget _buildSpaceName() {
    final displayText = (data.category?.isNotEmpty ?? false)
        ? data.category!
        : data.spaceTitle;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 20),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          displayText,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppTheme.slate.withValues(alpha: 0.7),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildSessionTitle() {
    return ConstrainedBox(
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
    );
  }

  Widget _buildKeeperRow() {
    return Row(
      children: [
        UserAvatar.fromUserSchema(data.author, radius: 14.12, borderWidth: 0),
        const SizedBox(width: 4),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'with ',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                    color: AppTheme.slate,
                  ),
                ),
                TextSpan(
                  text: data.author.name.value ?? '',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.slate,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 4),
        _buildAttendButton(),
      ],
    );
  }

  Widget _buildAttendButton() {
    if (isAttending) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.mauve,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: const Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: 12,
                vertical: 5,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TotemIcon(
                    TotemIcons.checkmark,
                    size: 14,
                    color: Colors.white,
                  ),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onAttendTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 15,
              vertical: 5,
            ),
            child: isLoading
                ? const SizedBox(
                    width: 40,
                    child: LoadingIndicator(size: 16, color: AppTheme.mauve),
                  )
                : const Text(
                    'Attend',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.mauve,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// A card widget displaying an upcoming session with its details and RSVP flow.
class UpcomingSessionCard extends ConsumerStatefulWidget {
  const UpcomingSessionCard({
    required this.data,
    super.key,
    this.onTap,
    this.image,
  });

  factory UpcomingSessionCard.fromSessionDetail(
    SessionDetailSchema session, {
    Key? key,
    VoidCallback? onTap,
  }) {
    return UpcomingSessionCard(
      key: key,
      data: UpcomingSessionData.fromSessionDetail(session),
      onTap: onTap,
    );
  }

  factory UpcomingSessionCard.fromSpaceAndSession(
    MobileSpaceDetailSchema space,
    NextSessionSchema session, {
    Key? key,
    VoidCallback? onTap,
  }) {
    return UpcomingSessionCard(
      key: key,
      data: UpcomingSessionData.fromSpaceAndSession(space, session),
      onTap: onTap,
    );
  }

  final UpcomingSessionData data;
  final VoidCallback? onTap;
  final ImageProvider? image;

  @override
  ConsumerState<UpcomingSessionCard> createState() =>
      _UpcomingSessionCardState();
}

class _UpcomingSessionCardState extends ConsumerState<UpcomingSessionCard> {
  final _notificationController = NotificationController();

  bool? _optimisticAttending;
  bool _loading = false;

  bool get _isAttending => _optimisticAttending ?? widget.data.attending;

  @override
  void didUpdateWidget(UpcomingSessionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.sessionSlug != widget.data.sessionSlug ||
        oldWidget.data.attending != widget.data.attending) {
      _optimisticAttending = null;
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return UpcomingSessionCardView(
      data: widget.data,
      isAttending: _isAttending,
      isLoading: _loading,
      image: widget.image,
      onTap: widget.onTap ?? () => _navigateToSession(context),
      onAttendTap: _handleAttend,
    );
  }

  Future<void> _handleAttend() async {
    if (_isAttending || _loading || !mounted) return;

    setState(() => _loading = true);

    try {
      final attending = await ref.read(
        rsvpConfirmProvider(widget.data.sessionSlug).future,
      );

      if (!mounted) return;

      if (attending) {
        setState(() {
          _optimisticAttending = true;
          _loading = false;
        });

        // ignore: unused_result
        ref.refresh(spacesSummaryProvider.future);
      } else {
        setState(() {
          _optimisticAttending = null;
          _loading = false;
        });
        if (mounted) {
          _notificationController.showError(
            context,
            icon: TotemIcons.spaces,
            title: 'Failed to attend',
            message: 'Please try again later',
          );
        }
      }
    } catch (e, stackTrace) {
      ErrorHandler.logError(
        e,
        stackTrace: stackTrace,
        message: 'Failed to attend session',
      );
      if (mounted) {
        setState(() {
          _optimisticAttending = null;
          _loading = false;
        });
        _notificationController.showError(
          context,
          icon: TotemIcons.spaces,
          title: 'Failed to attend',
          message: 'Please try again later',
        );
      }
    }
  }

  void _navigateToSession(BuildContext context) {
    context.push(
      RouteNames.spaceSession(widget.data.spaceSlug, widget.data.sessionSlug),
    );
  }
}
