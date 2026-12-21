import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

/// Height of every session panel header, matching the Messaging panel,
/// including its bottom border. Large text can make a header taller.
const double sessionPanelHeaderHeight = 68;

/// Horizontal inset shared by the panel header, body and footer.
const double sessionPanelHorizontalPadding = 20;

/// Title of a session panel header.
const TextStyle sessionPanelTitleStyle = TextStyle(
  color: AppTheme.textHeading,
  fontSize: 17,
  fontWeight: FontWeight.w500,
);

/// Secondary line under a session panel title. Dark enough for AA contrast
/// on the cream and card surfaces.
const TextStyle sessionPanelSubtitleStyle = TextStyle(
  color: AppTheme.deepGray,
  fontSize: 12,
  fontWeight: FontWeight.w400,
);

/// The close control of every session panel and sheet.
///
/// [label] is announced by screen readers and shown as the tooltip.
class SessionPanelCloseButton extends StatelessWidget {
  const SessionPanelCloseButton({
    required this.onPressed,
    this.label = 'Close',
    super.key,
  });

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      mouseCursor: SystemMouseCursors.click,
      padding: EdgeInsetsDirectional.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      icon: TotemIcon(
        TotemIcons.close,
        size: 18,
        color: onPressed == null ? AppTheme.gray : AppTheme.textHeading,
      ),
    );
  }
}

/// Title and optional subtitle laid out for a [SessionPanelHeader].
class SessionPanelTitle extends StatelessWidget {
  const SessionPanelTitle(this.title, {this.subtitle, super.key});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sessionPanelTitleStyle,
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sessionPanelSubtitleStyle,
          ),
      ],
    );
  }
}

/// The header bar of every session panel: title on the leading side, then
/// optional [trailing] actions, a divider and the close button.
class SessionPanelHeader extends StatelessWidget {
  const SessionPanelHeader({
    required this.title,
    required this.onClose,
    this.trailing,
    this.closeLabel = 'Close',
    this.closeKey,
    super.key,
  });

  /// Usually a [SessionPanelTitle].
  final Widget title;
  final VoidCallback? onClose;
  final Widget? trailing;
  final String closeLabel;
  final Key? closeKey;

  static const double _gap = 12;
  static const double _closeWidth = 32;

  /// Room the title keeps when [trailing] is wide, e.g. at large text sizes.
  static const double _minTitleWidth = 96;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    Widget row({Widget? trailing}) => Row(
      spacing: _gap,
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: title,
          ),
        ),
        ?trailing,
        const SizedBox(height: 44, child: VerticalDivider(width: 1)),
        SessionPanelCloseButton(
          key: closeKey,
          onPressed: onClose,
          label: closeLabel,
        ),
      ],
    );
    return Container(
      // A minimum rather than a fixed height, so large text can grow the
      // header. The bottom border counts towards it, and the content row
      // (at most the 48px touch target of the close button at normal text)
      // stays centered in the remaining height.
      constraints: const BoxConstraints(minHeight: sessionPanelHeaderHeight),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceCard,
        border: Border(bottom: BorderSide(color: AppTheme.divider)),
      ),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: sessionPanelHorizontalPadding,
      ),
      child: trailing == null
          ? row()
          : LayoutBuilder(
              // Scales the actions down rather than overflowing the header.
              builder: (context, constraints) => row(
                trailing: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.max(
                      0,
                      constraints.maxWidth -
                          _minTitleWidth -
                          3 * _gap -
                          1 -
                          _closeWidth,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: trailing,
                  ),
                ),
              ),
            ),
    );
  }
}

/// The layout every keeper-facing session panel shares: a
/// [SessionPanelHeader], a scrollable [body] and an optional [footer] on the
/// cream panel surface.
///
/// On wide layouts it fills the right-hand side panel card; on phones it is
/// the content of a bottom sheet, with [sheet] adding the drag handle and
/// letting the sheet size itself to its content.
class SessionPanelScaffold extends StatelessWidget {
  const SessionPanelScaffold({
    required this.title,
    required this.onClose,
    required this.body,
    this.subtitle,
    this.headerTrailing,
    this.footer,
    this.closeLabel = 'Close',
    this.closeKey,
    this.sheet = false,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Called by the close button; `null` disables it.
  final VoidCallback? onClose;
  final Widget body;

  /// Actions between the title and the close button, such as a busy spinner.
  final Widget? headerTrailing;

  /// Primary actions pinned under the body.
  final Widget? footer;
  final String closeLabel;
  final Key? closeKey;

  /// Whether the panel is presented as a phone bottom sheet.
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final footer = this.footer;
    return Material(
      color: AppTheme.cream,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sheet)
              const ColoredBox(
                color: AppTheme.surfaceCard,
                child: SheetDragHandle(),
              ),
            SessionPanelHeader(
              title: SessionPanelTitle(title, subtitle: subtitle),
              trailing: headerTrailing,
              onClose: onClose,
              closeLabel: closeLabel,
              closeKey: closeKey,
            ),
            Flexible(fit: sheet ? FlexFit.loose : FlexFit.tight, child: body),
            if (footer != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  sessionPanelHorizontalPadding,
                  12,
                  sessionPanelHorizontalPadding,
                  16,
                ),
                child: footer,
              ),
          ],
        ),
      ),
    );
  }
}

/// Padding for the scrolling body of a [SessionPanelScaffold].
const EdgeInsetsGeometry sessionPanelBodyPadding =
    EdgeInsetsDirectional.fromSTEB(
      sessionPanelHorizontalPadding,
      16,
      sessionPanelHorizontalPadding,
      16,
    );

/// A participant row in a keeper panel list: avatar, name, optional
/// [subtitle] and a [trailing] action.
class SessionPanelParticipantTile extends StatelessWidget {
  const SessionPanelParticipantTile({
    required this.avatar,
    required this.name,
    this.subtitle,
    this.trailing,
    this.trailingBelowWidth,
    this.onTap,
    this.highlighted = false,
    super.key,
  });

  final Widget avatar;
  final String name;
  final String? subtitle;
  final Widget? trailing;

  /// Moves [trailing] under the name, aligned to the end, when the tile is
  /// narrower than this width. Scaled with the text size, so larger text
  /// stacks on wider tiles. `null` keeps [trailing] on the name's row.
  final double? trailingBelowWidth;
  final VoidCallback? onTap;

  /// Marks the row, e.g. the participant who is speaking now.
  final bool highlighted;

  static const _radius = BorderRadius.all(Radius.circular(16));

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final trailing = this.trailing;
    final trailingBelowWidth = this.trailingBelowWidth;
    final shape = RoundedRectangleBorder(
      borderRadius: _radius,
      side: highlighted
          ? const BorderSide(color: AppTheme.mauve)
          : BorderSide.none,
    );
    final identity = <Widget>[
      ExcludeSemantics(child: SizedBox.square(dimension: 32, child: avatar)),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.slate,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sessionPanelSubtitleStyle,
              ),
          ],
        ),
      ),
    ];
    Widget tile(Widget content) => Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: Material(
        color: highlighted ? AppTheme.messagePurpleLight : AppTheme.white,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 10, 8),
              child: content,
            ),
          ),
        ),
      ),
    );

    final inline = Row(spacing: 12, children: [...identity, ?trailing]);
    if (trailing == null || trailingBelowWidth == null) return tile(inline);
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(trailingBelowWidth);
        if (!stack) return tile(inline);
        return tile(
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(spacing: 12, children: identity),
              Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
            ],
          ),
        );
      },
    );
  }
}

/// A participant's avatar sized for [SessionPanelParticipantTile].
class SessionPanelAvatar extends StatelessWidget {
  const SessionPanelAvatar({required this.slug, super.key});

  final String slug;

  @override
  Widget build(BuildContext context) {
    return UserAvatar.slug(slug, radius: 16, borderWidth: 0);
  }
}

/// Centered helper or empty-state copy inside a keeper panel body.
class SessionPanelMessage extends StatelessWidget {
  const SessionPanelMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.deepGray, fontSize: 14),
      ),
    );
  }
}
