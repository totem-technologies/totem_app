import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/permissions/media_permission_controller.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/permissions/platform_info.dart';
import 'package:totem_core/features/permissions/policy.dart';
import 'package:totem_core/features/permissions/ui/recovery.dart';
import 'package:totem_core/features/sessions/admission/session_admission_overlay.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';
import 'package:totem_core/features/sessions/media/local_media.dart';
import 'package:totem_core/features/sessions/media/media_devices_provider.dart';
import 'package:totem_core/features/sessions/media/room_media_providers.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/options/more_options_popup.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_camera_button.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_emoji_button.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_mic_button.dart';
import 'package:totem_core/features/sessions/widgets/session_dock_surface.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

typedef ActionBarButtonToggleCallback = AsyncValueSetter<bool>;

/// ghost = idle, muted = media off, emphasized = open sheet.
/// Keep muted and emphasized distinct — camera-off is not "sheet open".
enum ActionBarButtonRole {
  ghost,
  muted,
  emphasized;

  static ActionBarButtonRole media({required bool enabled}) {
    return enabled ? ghost : muted;
  }

  static ActionBarButtonRole sheet({required bool open}) {
    return open ? emphasized : ghost;
  }
}

/// Border width of [sessionDockDecoration]; counted in widthFor.
const _pillBorderWidth = 1.5;

@immutable
// Three named layouts (comfortable, phone, compact) plus a derived width;
// not a closed token set.
// ignore: use_enums
class _ActionBarMetrics {
  const _ActionBarMetrics({
    required this.buttonSize,
    required this.iconSize,
    required this.gap,
    required this.horizontalPadding,
    required this.verticalPadding,
  });

  /// Tablets/desktop. Smaller than [phone] on purpose: pointer input does
  /// not need the 48dp touch minimum.
  static const comfortable = _ActionBarMetrics(
    buttonSize: 44,
    iconSize: 22,
    gap: 6,
    horizontalPadding: 6,
    verticalPadding: 6,
  );

  /// Phones: Material minimum touch (48) with proportionally larger icons.
  static const phone = _ActionBarMetrics(
    buttonSize: 48,
    iconSize: 24,
    gap: 6,
    horizontalPadding: 6,
    verticalPadding: 6,
  );

  static const compact = _ActionBarMetrics(
    buttonSize: 40,
    iconSize: 20,
    gap: 4,
    horizontalPadding: 4,
    verticalPadding: 4,
  );

  final double buttonSize;
  final double iconSize;
  final double gap;
  final double horizontalPadding;
  final double verticalPadding;

  /// Width the pill needs to sit the given child count at these metrics.
  double widthFor(int childCount) {
    if (childCount <= 0) return 0;
    return childCount * buttonSize +
        (childCount - 1) * gap +
        horizontalPadding * 2 +
        _pillBorderWidth * 2;
  }
}

class _ActionBarScope extends InheritedWidget {
  const _ActionBarScope({
    required this.metrics,
    required this.onLightBackground,
    required super.child,
  });

  final _ActionBarMetrics metrics;

  /// Waiting-room / prejoin sits on cream; in-session sits on slate.
  /// Ghost chrome has to flip with that or cream icons vanish on cream.
  final bool onLightBackground;

  static _ActionBarScope? _maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_ActionBarScope>();
  }

  static _ActionBarMetrics of(BuildContext context) {
    return _maybeOf(context)?.metrics ?? _ActionBarMetrics.comfortable;
  }

  static bool lightBackgroundOf(BuildContext context) {
    return _maybeOf(context)?.onLightBackground ?? false;
  }

  @override
  bool updateShouldNotify(_ActionBarScope oldWidget) {
    return !identical(metrics, oldWidget.metrics) ||
        onLightBackground != oldWidget.onLightBackground;
  }
}

/// Dark DefaultTextStyle means the surrounding surface is light
/// (RoomBackground waiting-room sets body color to black).
bool _onLightBackground(BuildContext context) {
  final color = DefaultTextStyle.of(context).style.color;
  if (color == null) return false;
  return ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
}

class ActionBarButton extends StatefulWidget {
  const ActionBarButton({
    required this.child,
    required this.onPressed,
    this.semanticsLabel,
    this.square = true,
    this.role = ActionBarButtonRole.ghost,
    this.semanticsHint,
    super.key,
  });

  final Widget child;
  final VoidCallback? onPressed;

  final ActionBarButtonRole role;
  final bool square;

  final String? semanticsLabel;
  final String? semanticsHint;

  @override
  State<ActionBarButton> createState() => _ActionBarButtonState();
}

class _ActionBarButtonState extends State<ActionBarButton> {
  var _hovered = false;
  var _pressed = false;

  bool get _enabled => widget.onPressed != null;

  @override
  void didUpdateWidget(covariant ActionBarButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) _pressed = false;
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = _ActionBarScope.of(context);
    final onLightBackground = _ActionBarScope.lightBackgroundOf(context);
    final size = metrics.buttonSize;
    final role = widget.role;

    // Don't wash muted/emphasized fills — those colors already mean something.
    final showIdleWash =
        role == ActionBarButtonRole.ghost && _enabled && (_hovered || _pressed);

    // Ghost icons are cream on slate, slate on cream — never cream-on-cream.
    final ghostForeground = onLightBackground ? AppTheme.slate : AppTheme.cream;
    final ghostWash = (onLightBackground ? AppTheme.slate : AppTheme.white)
        .withValues(alpha: 0.16);

    final Color background;
    final Color foreground;
    switch (role) {
      case ActionBarButtonRole.muted:
        background = AppTheme.pinkTint;
        foreground = AppTheme.cream;
      case ActionBarButtonRole.emphasized:
        background = AppTheme.cream;
        foreground = AppTheme.slate;
      case ActionBarButtonRole.ghost:
        background = showIdleWash ? ghostWash : AppTheme.transparent;
        foreground = ghostForeground;
    }

    return Semantics(
      button: true,
      label: widget.semanticsLabel,
      hint: widget.semanticsHint,
      enabled: _enabled,
      excludeSemantics: widget.semanticsLabel != null,
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => _setHovered(true),
        onExit: (_) {
          _setHovered(false);
          _setPressed(false);
        },
        child: GestureDetector(
          // Unfilled ghost circles still need a hit target.
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: _enabled ? (_) => _setPressed(true) : null,
          onTapUp: _enabled ? (_) => _setPressed(false) : null,
          onTapCancel: _enabled ? () => _setPressed(false) : null,
          child: AnimatedScale(
            scale: _pressed ? 0.96 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _enabled ? 1 : 0.4,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: background,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: foreground,
                      size: metrics.iconSize,
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: foreground),
                      child: SizedBox.square(
                        dimension: widget.square ? metrics.iconSize : null,
                        child: widget.child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActionBarShortcut {
  const ActionBarShortcut({required this.label, required this.logicalKeys});

  static const LogicalKeyboardKey microphoneKey = LogicalKeyboardKey.keyZ;
  static const LogicalKeyboardKey cameraKey = LogicalKeyboardKey.keyX;
  static const LogicalKeyboardKey chatKey = LogicalKeyboardKey.keyC;
  static const List<LogicalKeyboardKey> reactionKeys = [
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.keyF,
    LogicalKeyboardKey.keyG,
    LogicalKeyboardKey.keyH,
    LogicalKeyboardKey.keyJ,
  ];

  static const microphone = ActionBarShortcut(
    label: 'Toggle microphone',
    logicalKeys: [microphoneKey],
  );
  static const camera = ActionBarShortcut(
    label: 'Toggle camera',
    logicalKeys: [cameraKey],
  );
  static const chat = ActionBarShortcut(
    label: 'Open chat',
    logicalKeys: [chatKey],
  );
  static const reactions = ActionBarShortcut(
    label: 'Send reaction',
    logicalKeys: reactionKeys,
  );

  final String label;
  final List<LogicalKeyboardKey> logicalKeys;

  String get keyLabels => logicalKeys.map((key) => key.keyLabel).join(', ');
}

class ActionBarTooltip extends StatelessWidget {
  const ActionBarTooltip({
    required this.message,
    required this.child,
    super.key,
  });

  final String message;
  final Widget child;

  static bool get isDesktopWeb =>
      kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.macOS ||
        TargetPlatform.windows ||
        TargetPlatform.linux => true,
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.fuchsia => false,
      };

  @override
  Widget build(BuildContext context) {
    if (!isDesktopWeb) return child;

    return Tooltip(
      message: message,
      excludeFromSemantics: true,
      preferBelow: false,
      child: child,
    );
  }
}

class ActionBarShortcutTooltip extends StatelessWidget {
  const ActionBarShortcutTooltip({
    required this.shortcut,
    required this.child,
    super.key,
  });

  final ActionBarShortcut shortcut;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ActionBarTooltip(
      message: '${shortcut.label} (${shortcut.keyLabels})',
      child: child,
    );
  }
}

class ActionBar extends StatelessWidget {
  const ActionBar({required this.children, super.key});

  final List<Widget> children;

  /// Waiting-room chrome (cream gradient) vs in-session slate.
  static bool onLightBackgroundOf(BuildContext context) {
    return _ActionBarScope.lightBackgroundOf(context);
  }

  static double gapOf(BuildContext context) {
    return _ActionBarScope.of(context).gap;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = _resolveMetrics(context, constraints);
        final onLightBackground = _onLightBackground(context);

        return _ActionBarScope(
          metrics: metrics,
          onLightBackground: onLightBackground,
          child: IconTheme.merge(
            data: IconThemeData(size: metrics.iconSize),
            child: RepaintBoundary(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 20),
                child: DecoratedBox(
                  decoration: sessionDockDecoration(
                    onLightBackground: onLightBackground,
                  ),
                  child: Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: metrics.horizontalPadding,
                      vertical: metrics.verticalPadding,
                    ),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeInOut,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: metrics.gap,
                        children: [for (final child in children) child],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// LayoutBuilder reports incoming constraints. A non-flex Row child gets
  /// `maxWidth: infinity`, so we cannot key compact off that alone.
  ///
  /// Phones prefer phone metrics (≥48dp touch targets). Tablets/desktop
  /// prefer comfortable. Either falls back to compact only when the
  /// *finite* constraint (or the screen width, when unbounded) cannot fit
  /// `children.length` via widthFor.
  _ActionBarMetrics _resolveMetrics(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final isPhone = ViewportResolver.getViewportKind(context).isSmall;
    final preferred = isPhone
        ? _ActionBarMetrics.phone
        : _ActionBarMetrics.comfortable;

    final availableWidth = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : MediaQuery.sizeOf(context).width;
    if (availableWidth < preferred.widthFor(children.length)) {
      return _ActionBarMetrics.compact;
    }
    return preferred;
  }
}

/// The action bar displayed in the pre join screen.
class PrejoinActionBar extends ConsumerWidget {
  const PrejoinActionBar({
    required this.locked,
    required this.microphoneLevel,
    required this.isMicOn,
    required this.onToggleMic,
    required this.isSpeakerOn,
    required this.onToggleSpeaker,
    required this.isCameraOn,
    required this.onToggleCamera,
    required this.cameraFacing,
    required this.selectedCameraDeviceId,
    required this.onCameraFacingChanged,
    required this.onCameraDeviceSelected,
    this.microphoneProblem,
    this.cameraProblem,
    this.onOpenChat,
    super.key,
  });

  final bool locked;
  final MicrophoneLevelBuilder? microphoneLevel;

  /// Why each preview device isn't working, for its badge.
  final DeviceProblem? microphoneProblem;
  final DeviceProblem? cameraProblem;
  final VoidCallback? onOpenChat;
  final bool isMicOn;
  final AsyncCallback onToggleMic;
  final bool isSpeakerOn;
  final VoidCallback onToggleSpeaker;
  final bool isCameraOn;
  final VoidCallback onToggleCamera;
  final CameraFacing cameraFacing;
  final String? selectedCameraDeviceId;
  final ValueChanged<CameraFacing> onCameraFacingChanged;
  final ValueChanged<MediaDeviceInfo> onCameraDeviceSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    final directUnread = accountSlug == null
        ? 0
        : ref.watch(inboxUnreadProvider(accountSlug)).totalUnreadCount;
    final cameraDevices = ref.watch(cameraDevicesProvider);
    final permissions = ref.watch(mediaPermissionControllerProvider);
    final platform = ref.watch(platformInfoProvider);
    return PrejoinActionBarView(
      locked: locked,
      microphoneLevel: microphoneLevel,
      microphoneNeedsAttention: needsAttention(
        permissions?.microphone,
        microphoneProblem,
        platform,
      ),
      isMicOn: isMicOn,
      onToggleMic: onToggleMic,
      isSpeakerOn: isSpeakerOn,
      onToggleSpeaker: onToggleSpeaker,
      isCameraOn: isCameraOn,
      onToggleCamera: onToggleCamera,
      cameraFacing: cameraFacing,
      availableCameraDevices: cameraDevices,
      selectedCameraDeviceId: selectedCameraDeviceId,
      onCameraFacingChanged: onCameraFacingChanged,
      onCameraDeviceSelected: onCameraDeviceSelected,
      cameraNeedsAttention: needsAttention(
        permissions?.camera,
        cameraProblem,
        platform,
      ),
      onOpenChat: onOpenChat,
      hasUnreadMessages: directUnread > 0,
    );
  }
}

/// Provider-free presentation for the pre-join media controls.
class PrejoinActionBarView extends StatelessWidget {
  const PrejoinActionBarView({
    required this.locked,
    required this.microphoneLevel,
    required this.microphoneNeedsAttention,
    required this.isMicOn,
    required this.onToggleMic,
    required this.isSpeakerOn,
    required this.onToggleSpeaker,
    required this.isCameraOn,
    required this.onToggleCamera,
    required this.cameraFacing,
    required this.availableCameraDevices,
    required this.selectedCameraDeviceId,
    required this.onCameraFacingChanged,
    required this.onCameraDeviceSelected,
    required this.cameraNeedsAttention,
    this.onOpenChat,
    this.hasUnreadMessages = false,
    super.key,
  });

  final bool locked;
  final MicrophoneLevelBuilder? microphoneLevel;
  final bool microphoneNeedsAttention;
  final bool isMicOn;
  final AsyncCallback onToggleMic;
  final bool isSpeakerOn;
  final VoidCallback onToggleSpeaker;
  final bool isCameraOn;
  final VoidCallback onToggleCamera;
  final CameraFacing cameraFacing;
  final List<MediaDeviceInfo> availableCameraDevices;
  final String? selectedCameraDeviceId;
  final ValueChanged<CameraFacing> onCameraFacingChanged;
  final ValueChanged<MediaDeviceInfo> onCameraDeviceSelected;
  final bool cameraNeedsAttention;
  final VoidCallback? onOpenChat;
  final bool hasUnreadMessages;

  @override
  Widget build(BuildContext context) {
    final microphoneButton = ActionBarShortcutTooltip(
      shortcut: ActionBarShortcut.microphone,
      child: ActionBarMicButton(
        microphoneLevel: microphoneLevel,
        isMicOn: isMicOn,
        onToggle: !locked ? (v) => onToggleMic() : null,
        needsAttention: microphoneNeedsAttention,
      ),
    );
    final cameraButton = ActionBarShortcutTooltip(
      shortcut: ActionBarShortcut.camera,
      child: ActionBarCameraSwitcherButton(
        isCameraOn: isCameraOn,
        onToggle: locked ? null : onToggleCamera,
        cameraFacing: cameraFacing,
        availableCameraDevices: availableCameraDevices,
        selectedCameraDeviceId:
            selectedCameraDeviceId ?? availableCameraDevices.firstOrNull?.id,
        onCameraFacingChanged: onCameraFacingChanged,
        onCameraDeviceSelected: onCameraDeviceSelected,
        needsAttention: cameraNeedsAttention,
      ),
    );

    return ActionBar(
      key: SessionActionBar.actionBarKey,
      children: [
        microphoneButton,
        // ActionBarSpeakerButton(
        //   isSpeakerOn: isSpeakerOn,
        //   onSpeakerToggled: locked
        //       ? null
        //       : (v) => onToggleSpeaker(),
        // ),
        cameraButton,
        if (onOpenChat != null)
          ActionBarTooltip(
            message: 'Direct messages',
            child: ActionBarButton(
              semanticsLabel: hasUnreadMessages
                  ? 'Direct messages, unread'
                  : 'Direct messages',
              onPressed: onOpenChat,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const TotemIcon(TotemIcons.chat),
                  if (hasUnreadMessages)
                    Container(
                      height: 4,
                      width: 4,
                      decoration: const BoxDecoration(
                        color: AppTheme.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class SessionActionBar extends ConsumerWidget {
  const SessionActionBar({super.key});

  static final GlobalKey actionBarKey = GlobalKey();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(
      authControllerProvider.select((auth) => auth.user),
    );
    final session = ref.watch(currentSessionProvider);
    final currentScreen = ref.watch(resolveCurrentScreenProvider);
    final localIdentity = ref.watch(localParticipantIdentityProvider);
    final totemState = ref.watch(
      currentSessionStateProvider.select(
        (state) => state == null
            ? null
            : (
                status: state.roomState.status,
                speaker: state.speakingNow,
                hasKeeper: state.hasKeeper,
              ),
      ),
    );

    if (session == null || currentScreen == null || localIdentity == null) {
      return const SizedBox.shrink();
    }

    final deviceProvider = sessionDeviceControllerProvider(session);
    final deviceState = ref.watch(deviceProvider);
    final roomMedia = ref.watch(roomMediaProvider);

    final microphoneButton = ActionBarShortcutTooltip(
      shortcut: ActionBarShortcut.microphone,
      child: ActionBarMicButton(
        microphoneLevel: roomMedia != null && deviceState.hasMicrophoneTrack
            ? (color, iconSize, barCount) => roomMedia.localMicrophoneLevel(
                color: color,
                iconSize: iconSize,
                barCount: barCount,
              )
            : null,
        isMicOn: deviceState.isMicrophoneOn,
        requiresUnmuteConfirmation:
            totemState?.status == RoomStatus.active &&
            totemState?.hasKeeper == true &&
            totemState?.speaker != localIdentity,
        needsAttention: needsAttention(
          ref.watch(mediaPermissionControllerProvider)?.microphone,
          deviceState.microphoneProblem,
          ref.watch(platformInfoProvider),
        ),
        onToggle: (shouldEnable) async {
          if (shouldEnable) {
            // Asks for permission where needed and explains a failure, the
            // same as the camera (X13).
            await turnOnMedia(
              context,
              ref,
              ref.read(deviceProvider.notifier).control(MediaKind.microphone),
            );
          } else {
            await ref.read(deviceProvider.notifier).disableMicrophone();
          }
        },
      ),
    );

    final cameraButton = ActionBarShortcutTooltip(
      shortcut: ActionBarShortcut.camera,
      child: SessionActionBarCameraButton(session: session),
    );

    final emojiBarButton = ActionBarShortcutTooltip(
      shortcut: ActionBarShortcut.reactions,
      child: ActionBarEmojiButton(
        onEmojiSelected: (emoji) {
          session.messaging.sendReaction(emoji);
        },
      ),
    );

    const chatButton = ActionBarChatButton();
    const moreButton = _ActionBarMoreButton();

    switch (currentScreen) {
      case RoomScreen.error:
      case RoomScreen.disconnected:
      case RoomScreen.loading:
        return const SizedBox.shrink();
      case RoomScreen.listening:
        return SessionAdmissionQueueControl(
          child: ActionBar(
            key: SessionActionBar.actionBarKey,
            children: [
              microphoneButton,
              cameraButton,
              emojiBarButton,
              chatButton,
              moreButton,
            ],
          ),
        );
      case RoomScreen.speaking:
      case RoomScreen.passing:
        return SessionAdmissionQueueControl(
          child: ActionBar(
            key: SessionActionBar.actionBarKey,
            children: [microphoneButton, cameraButton, chatButton, moreButton],
          ),
        );
      case RoomScreen.receiving:
        return SessionAdmissionQueueControl(
          child: ActionBar(
            key: SessionActionBar.actionBarKey,
            children: [
              if (currentUser?.isStaff == true) microphoneButton,
              cameraButton,
              chatButton,
              moreButton,
            ],
          ),
        );
    }
  }
}

class _ActionBarMoreButton extends ConsumerStatefulWidget {
  const _ActionBarMoreButton();

  @override
  ConsumerState<_ActionBarMoreButton> createState() =>
      _ActionBarMoreButtonState();
}

class _ActionBarMoreButtonState extends ConsumerState<_ActionBarMoreButton> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final sessionEvent = ref.watch(currentSessionEventProvider);
    final hasSessionState = ref.watch(
      currentSessionStateProvider.select((state) => state != null),
    );
    final canOpen = sessionEvent != null && hasSessionState;
    final tooltip = MaterialLocalizations.of(context).moreButtonTooltip;

    return ExcludeFocus(
      child: ActionBarTooltip(
        message: tooltip,
        child: ActionBarButton(
          semanticsLabel: tooltip,
          role: ActionBarButtonRole.sheet(open: _open),
          onPressed: canOpen
              ? () async {
                  setState(() => _open = true);
                  try {
                    final state = ref.read(currentSessionStateProvider);
                    if (state != null) {
                      await showOptionsSheet(context, state, sessionEvent);
                    }
                  } finally {
                    if (mounted) setState(() => _open = false);
                  }
                }
              : null,
          child: const TotemIcon(TotemIcons.more),
        ),
      ),
    );
  }
}
