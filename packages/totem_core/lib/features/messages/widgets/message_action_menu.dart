import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/totem_icons.dart';

class MessageActionMenu extends StatefulWidget {
  const MessageActionMenu({
    required this.builder,
    this.onEdit,
    this.onDelete,
    this.onUnsend,
    this.onOpen,
    this.onClose,
    this.onRemoved,
    this.backgroundColor = AppTheme.white,
    this.foregroundColor = AppTheme.slate,
    this.expiresAt,
    super.key,
  });

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onUnsend;
  final ValueGetter<bool>? onOpen;
  final VoidCallback? onClose;
  final VoidCallback? onRemoved;
  final Color backgroundColor;
  final Color foregroundColor;
  final DateTime? expiresAt;
  final Widget Function(Widget action, VoidCallback openMenu, bool isOpen)
  builder;

  @override
  State<MessageActionMenu> createState() => _MessageActionMenuState();
}

class _MessageActionMenuState extends State<MessageActionMenu> {
  final _controller = MenuController();
  final GlobalKey _anchorKey = GlobalKey();
  final GlobalKey _triggerKey = GlobalKey();
  Timer? _expirationTimer;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _scheduleExpiration();
  }

  @override
  void didUpdateWidget(covariant MessageActionMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) _scheduleExpiration();
  }

  void _scheduleExpiration() {
    _expirationTimer?.cancel();
    _expired =
        widget.expiresAt != null && DateTime.now().isAfter(widget.expiresAt!);
    final expiresAt = widget.expiresAt;
    if (expiresAt == null || _expired) return;
    _expirationTimer = Timer(expiresAt.difference(DateTime.now()), () {
      if (!mounted) return;
      setState(() => _expired = true);
      _controller.close();
    });
  }

  VoidCallback? _available(VoidCallback? action) {
    if (action == null || _expired) return null;
    final expiresAt = widget.expiresAt;
    if (expiresAt != null && DateTime.now().isAfter(expiresAt)) {
      return null;
    }
    return action;
  }

  @override
  void dispose() {
    _expirationTimer?.cancel();
    widget.onRemoved?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget item(
      String label,
      String icon,
      VoidCallback? onPressed, {
      bool destructive = false,
    }) => MenuItemButton(
      style: MenuItemButton.styleFrom(
        foregroundColor: destructive
            ? AppTheme.errorColor
            : widget.foregroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      leadingIcon: TotemIcon(icon, size: 16),
      onPressed: onPressed,
      child: Text(label),
    );

    return MenuAnchor(
      key: _anchorKey,
      controller: _controller,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(widget.backgroundColor),
        elevation: const WidgetStatePropertyAll(8),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20)),
          ),
        ),
      ),
      menuChildren: [
        if (_available(widget.onEdit) != null)
          item('Edit message', TotemIcons.edit, _available(widget.onEdit)),
        if (_available(widget.onDelete) != null)
          item(
            'Delete message',
            TotemIcons.delete,
            _available(widget.onDelete),
          ),
        if (widget.onUnsend != null)
          item('Unsend', TotemIcons.delete, widget.onUnsend, destructive: true),
      ],
      onClose: widget.onClose,
      builder: (context, controller, child) {
        void openMenu() {
          if (_available(widget.onEdit) == null &&
              _available(widget.onDelete) == null &&
              _available(widget.onUnsend) == null) {
            return;
          }
          if (controller.isOpen || !(widget.onOpen?.call() ?? true)) return;
          final anchor = _anchorKey.currentContext?.findRenderObject();
          final trigger = _triggerKey.currentContext?.findRenderObject();
          if (anchor is RenderBox && trigger is RenderBox) {
            final triggerOrigin = trigger.localToGlobal(Offset.zero);
            final anchorOrigin = anchor.localToGlobal(Offset.zero);
            controller.open(
              position: Offset(
                triggerOrigin.dx - anchorOrigin.dx,
                triggerOrigin.dy - anchorOrigin.dy + trigger.size.height,
              ),
            );
          } else {
            controller.open();
          }
        }

        final trigger = IconButton(
          key: _triggerKey,
          visualDensity: VisualDensity.compact,
          tooltip: 'More message actions',
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              openMenu();
            }
          },
          color: widget.foregroundColor,
          icon: const RotatedBox(
            quarterTurns: 1,
            child: TotemIcon(TotemIcons.more, size: 14),
          ),
        );
        return widget.builder(trigger, openMenu, controller.isOpen);
      },
    );
  }
}
