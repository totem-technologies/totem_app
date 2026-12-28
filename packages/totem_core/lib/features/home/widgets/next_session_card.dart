import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/shared/date.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/session_metadata.dart';
import 'package:totem_core/shared/widgets/totem_image.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

/// A card widget displaying the user's next session.
class NextSessionCard extends StatelessWidget {
  NextSessionCard({
    required SessionDetailSchema session,
    super.key,
    this.onTap,
    this.image,
  }) : data = UpcomingSessionData.fromSessionDetail(session);

  const NextSessionCard.fromData({
    required this.data,
    super.key,
    this.onTap,
    this.image,
  });

  final UpcomingSessionData data;
  final VoidCallback? onTap;
  final ImageProvider? image;

  static const double _borderRadius = 20;
  static const double _imageAspectRatio = 16 / 9;

  /// Shared tablet height: caps the hero image on portrait tablets and acts as
  /// the minimum card height on landscape tablets so the sessions list below
  /// remains visible while larger text scales can still expand the card.
  static const double _tabletHeight = 280;
  static const int _tabletLandscapeImageFlex = 45;
  static const int _tabletLandscapeDetailsFlex = 55;

  @override
  Widget build(BuildContext context) {
    final formattedDate = formatShortDate(data.start);
    final formattedTime = formatTimeOnly(data.start);
    final formattedTimePeriod = formatTimePeriod(data.start);

    final semanticLabel = [
      data.sessionTitle,
      formattedDate,
      '$formattedTime $formattedTimePeriod',
      if (data.attending) 'Attending' else '${data.seatsLeft} seats left',
      'with ${data.author.name.value ?? ''}',
    ].join(', ');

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
    if (context.isTabletLandscape) {
      // Wide tablets: image beside the details. Uses a minimum height so
      // larger system text scales expand cleanly instead of overflowing.
      content = IntrinsicHeight(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _tabletHeight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: _tabletLandscapeImageFlex,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: TotemImage(imageUrl: data.imageUrl, image: image),
                    ),
                  ],
                ),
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
        ),
      );
    } else if (context.isTabletLayout) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: _tabletHeight,
            width: double.infinity,
            child: TotemImage(imageUrl: data.imageUrl, image: image),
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
            child: TotemImage(imageUrl: data.imageUrl, image: image),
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

    // Size each item to its content while everything fits, and only shrink
    // items (with ellipsis) when the row is too narrow, e.g. at large text
    // scales. Plain Flexible children would each be capped at an equal share
    // of the width, which truncates "Tomorrow" and "Attending" on phones.
    return _ContentSizedRow(
      spacing: 24,
      children: [
        SessionMetadataItem(
          icon: TotemIcons.calendar,
          text: formattedDate,
          iconSize: iconSize,
          spacing: spacing,
          textStyle: textStyle,
          ellipsize: true,
        ),
        SessionTimeMetadata(
          time: formattedTime,
          period: formattedTimePeriod,
          iconSize: iconSize,
          iconSpacing: spacing,
          periodSpacing: spacing,
          timeStyle: textStyle,
          periodStyle: periodStyle,
          ellipsize: true,
        ),
        if (data.attending)
          const Row(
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
          )
        else
          SessionSeatsMetadata(
            seatsLeft: data.seatsLeft,
            iconSize: iconSize,
            iconSpacing: spacing,
            labelSpacing: spacing,
            countStyle: textStyle,
            labelStyle: periodStyle,
            ellipsize: true,
          ),
      ],
    );
  }

  Widget _buildSpaceTitle() {
    return Text(
      data.spaceTitle,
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
      data.sessionTitle,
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
        UserAvatar.fromUserSchema(data.author, radius: 16, borderWidth: 0),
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
            data.author.name.value ?? '',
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
    context.push(RouteNames.spaceSession(data.spaceSlug, data.sessionSlug));
  }
}

/// Lays children out in a horizontal row separated by [spacing].
///
/// Each child gets its intrinsic width while all children fit. When they do
/// not fit, the spare width is shared so that children narrower than an equal
/// share keep their intrinsic width and only the wider ones shrink. Unlike
/// [Flexible] children in a [Row], a short item is never squeezed just
/// because a sibling is long.
class _ContentSizedRow extends MultiChildRenderObjectWidget {
  const _ContentSizedRow({required super.children, this.spacing = 0});

  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderContentSizedRow(
      spacing: spacing,
      textDirection: Directionality.of(context),
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderContentSizedRow renderObject,
  ) {
    renderObject
      ..spacing = spacing
      ..textDirection = Directionality.of(context);
  }
}

class _ContentSizedRowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderContentSizedRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ContentSizedRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ContentSizedRowParentData> {
  _RenderContentSizedRow({
    required this._spacing,
    required this._textDirection,
  });

  static const double _measureWidth = 100000;
  static const double _roundingSlack = 1;

  double get spacing => _spacing;
  double _spacing;
  set spacing(double value) {
    if (_spacing == value) return;
    _spacing = value;
    markNeedsLayout();
  }

  TextDirection get textDirection => _textDirection;
  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ContentSizedRowParentData) {
      child.parentData = _ContentSizedRowParentData();
    }
  }

  List<RenderBox> get _children {
    final children = <RenderBox>[];
    var child = firstChild;
    while (child != null) {
      children.add(child);
      child = childAfter(child);
    }
    return children;
  }

  double get _totalSpacing {
    final count = childCount;
    return count > 1 ? spacing * (count - 1) : 0;
  }

  /// Width assigned to each child, given its intrinsic width.
  static List<double> _allocate(List<double> intrinsic, double available) {
    final widths = List<double>.filled(intrinsic.length, 0);
    final pending = List<int>.generate(intrinsic.length, (i) => i);
    var remaining = available;
    while (pending.isNotEmpty) {
      final share = remaining / pending.length;
      final fitting = pending
          .where((i) => intrinsic[i] <= share + 0.01)
          .toList();
      if (fitting.isEmpty) {
        for (final i in pending) {
          widths[i] = share;
        }
        break;
      }
      for (final i in fitting) {
        widths[i] = intrinsic[i];
        remaining -= intrinsic[i];
        pending.remove(i);
      }
    }
    return widths;
  }

  List<double> _childWidths(List<RenderBox> children, double maxWidth) {
    final intrinsic = [
      // Measure with a loose, very wide constraint rather than
      // getMaxIntrinsicWidth: a Row with several Flexible texts reports an
      // intrinsic width larger than its natural width.
      for (final child in children)
        child.getDryLayout(const BoxConstraints(maxWidth: _measureWidth)).width,
    ];
    if (!maxWidth.isFinite) return intrinsic;
    final available = (maxWidth - _totalSpacing).clamp(0.0, double.infinity);
    final widths = _allocate(intrinsic, available);
    // Give children that keep their natural width a little slack, using any
    // spare room, so rounding does not clip the last glyph into an ellipsis.
    var spare = available - widths.fold(0.0, (sum, w) => sum + w);
    for (var i = 0; i < widths.length && spare > 0; i++) {
      if (widths[i] + 0.01 < intrinsic[i]) continue;
      final extra = spare < _roundingSlack ? spare : _roundingSlack;
      widths[i] += extra;
      spare -= extra;
    }
    return widths;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      computeMaxIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) {
    var width = _totalSpacing;
    for (final child in _children) {
      width += child.getMaxIntrinsicWidth(height);
    }
    return width;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) {
    final children = _children;
    final widths = _childWidths(children, width);
    var height = 0.0;
    for (var i = 0; i < children.length; i++) {
      final childHeight = children[i].getMaxIntrinsicHeight(widths[i]);
      if (childHeight > height) height = childHeight;
    }
    return height;
  }

  Size _computeSize(
    BoxConstraints constraints,
    ChildLayouter layoutChild,
    List<Size> childSizes,
  ) {
    final children = _children;
    final widths = _childWidths(children, constraints.maxWidth);
    var width = _totalSpacing;
    var height = 0.0;
    for (var i = 0; i < children.length; i++) {
      final size = layoutChild(
        children[i],
        BoxConstraints(maxWidth: widths[i], maxHeight: constraints.maxHeight),
      );
      childSizes.add(size);
      width += size.width;
      if (size.height > height) height = size.height;
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    return _computeSize(constraints, ChildLayoutHelper.dryLayoutChild, []);
  }

  @override
  void performLayout() {
    final childSizes = <Size>[];
    size = _computeSize(constraints, ChildLayoutHelper.layoutChild, childSizes);
    final children = _children;
    final rtl = textDirection == TextDirection.rtl;
    var offset = rtl ? size.width : 0.0;
    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      final parentData = child.parentData! as _ContentSizedRowParentData;
      final childWidth = childSizes[i].width;
      if (rtl) offset -= childWidth;
      parentData.offset = Offset(
        offset,
        (size.height - childSizes[i].height) / 2,
      );
      if (rtl) {
        offset -= spacing;
      } else {
        offset += childWidth + spacing;
      }
    }
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    return defaultComputeDistanceToHighestActualBaseline(baseline);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }
}
