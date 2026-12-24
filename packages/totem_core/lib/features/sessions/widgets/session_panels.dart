import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/sessions/admission/declined_participants_modal.dart';
import 'package:totem_core/features/sessions/admission/session_admission_overlay.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/providers/emoji_reactions_provider.dart';
import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/chat.dart';
import 'package:totem_core/features/sessions/screens/options/leave_session_confirmation_dialog.dart';
import 'package:totem_core/features/sessions/screens/options/more_options_popup.dart';
import 'package:totem_core/features/sessions/widgets/background.dart';
import 'package:totem_core/features/sessions/widgets/banned_participants_modal.dart';
import 'package:totem_core/features/sessions/widgets/participant_reorder_modal.dart';
import 'package:totem_core/features/sessions/widgets/session_keyboard_shortcuts.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_prompts_modal.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/notifications.dart';

class _SessionPanelRouteObserver extends NavigatorObserver {
  VoidCallback? onRoutesChanged;
  final List<Route<dynamic>> panelRoutes = [];
  final List<Route<dynamic>> transientRoutes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) transientRoutes.add(route);
    switch (route.settings.name) {
      case sessionChatRouteName:
      case sessionPromptsRouteName:
      case sessionAdmissionRouteName:
      case sessionReorderParticipantsRouteName:
      case sessionBannedParticipantsRouteName:
      case sessionDeclinedParticipantsRouteName:
        panelRoutes.add(route);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    transientRoutes.remove(route);
    onRoutesChanged?.call();
    panelRoutes.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    transientRoutes.remove(route);
    onRoutesChanged?.call();
    panelRoutes.remove(route);
  }
}

class _DockedSessionPanels extends ConsumerWidget {
  const _DockedSessionPanels({
    required this.sessionSlug,
    required this.panel,
    this.keeperSlug,
    this.isKeeper,
  });
  final SessionPanel panel;
  final String sessionSlug;
  final String? keeperSlug;
  final bool? isKeeper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isKeeper = ref.watch(isCurrentUserKeeperProvider);
    final selected = this.panel.keeperOnly && !isKeeper
        ? SessionPanel.none
        : this.panel;
    final Widget? panel = switch (selected) {
      SessionPanel.none => null,
      SessionPanel.chat => SessionChatPanel(
        embedded: true,
        sessionSlug: sessionSlug,
        initialKeeperSlug: keeperSlug,
        initialIsKeeper: isKeeper,
      ),
      SessionPanel.prompts => SessionPromptsModal(sessionSlug: sessionSlug),
      SessionPanel.admission => const SessionAdmissionPanel(),
      SessionPanel.reorder => const ParticipantReorderWidget(),
      SessionPanel.banned => const BannedParticipantsPanel(),
      SessionPanel.declined => const DeclinedParticipantsPanel(),
    };

    return DockedSessionSidePanel(
      open: panel != null,
      onDismiss: () => closeDockedSessionPanel(ref),
      child: panel,
    );
  }
}

/// Opens the shared room chat in Direct mode, even before a session connects.
void openSessionDirectInbox(WidgetRef ref, String sessionSlug) {
  ref.read(sessionDirectChatProvider(sessionSlug).notifier).clearConversation();
  ref.read(sessionPresentationProvider.notifier).openDirectChat();
}

/// Closes the open session panel. Returns whether one was open.
///
/// A busy panel stays open but still counts as handled, so Escape and back
/// don't fall through to the room. A keeper-only panel selected for someone
/// who isn't the keeper is hidden, so it closes without counting.
bool closeDockedSessionPanel(WidgetRef ref) {
  final presentation = ref.read(sessionPresentationProvider);
  if (presentation.panel == SessionPanel.none) return false;
  if (presentation.panel.keeperOnly && !ref.read(isCurrentUserKeeperProvider)) {
    ref
        .read(sessionPresentationProvider.notifier)
        .closePanel(expectedPanel: presentation.panel);
    return false;
  }
  if (presentation.busy) return true;
  ref.read(sessionPresentationProvider.notifier).closePanel();
  return true;
}

/// Owns the room's nested routes and responsive panel presentation.
///
/// Keep this mounted around loading and ended views so pending presentation
/// callbacks and per-session panel state share the room's lifetime. Without an
/// active [session], [connectionState], and [roomStatus], only [child] is shown.
class SessionPanels extends ConsumerStatefulWidget {
  const SessionPanels({
    required this.sessionSlug,
    required this.child,
    this.session,
    this.connectionState,
    this.roomStatus,
    this.enableEmojiReactions = false,
    this.orientationBuilder,
    this.directInboxOnly = false,
    this.enableDirectNotifications = false,
    this.directInboxKeeperSlug,
    this.directInboxIsKeeper,
    super.key,
  });

  final String sessionSlug;
  final Widget child;
  final SessionController? session;
  final RoomConnectionState? connectionState;
  final RoomStatus? roomStatus;
  final bool enableEmojiReactions;
  final Widget Function(BuildContext context, bool docked)? orientationBuilder;

  /// Hosts the shared Direct inbox before a LiveKit session exists.
  final bool directInboxOnly;
  final bool enableDirectNotifications;
  final String? directInboxKeeperSlug;
  final bool? directInboxIsKeeper;

  @override
  ConsumerState<SessionPanels> createState() => _SessionPanelsState();
}

class _SessionPanelsState extends ConsumerState<SessionPanels>
    with WidgetsBindingObserver {
  final _roomNavigatorKey = GlobalKey<NavigatorState>();
  final _roomNavigatorObserver = _SessionPanelRouteObserver();
  bool _dismissedForDisconnect = false;
  bool _overlayPresenting = false;
  bool _handlingLeaveRequest = false;
  String? _registeredNotificationSessionSlug;

  /// Supersedes old presentation futures during layout handover or disconnect.
  int _presentationGeneration = 0;
  bool _presentationSyncScheduled = false;
  bool? _lastDocked;
  int? _lastViewportTier;
  SessionPresentationState? _resizeDismissal;
  SessionPanel? _presentedPanel;
  SessionPanel _renderedPanel = SessionPanel.none;
  bool _promptSaving = false;
  bool get _hasChildRoute => _roomNavigatorObserver.transientRoutes.any(
    (route) =>
        route.isActive && !_roomNavigatorObserver.panelRoutes.contains(route),
  );
  final _directNotificationController = NotificationController();
  final _seenDirectMessageIds = <String>{};
  String? _directNotificationAccountSlug;
  bool _directInboxInitialized = false;
  bool _appResumed = true;
  bool get _ownsDirectNotifications =>
      widget.directInboxOnly || widget.enableDirectNotifications;

  @override
  void initState() {
    super.initState();
    if (_ownsDirectNotifications) _initializeDirectNotificationOwner();
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _appResumed =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _roomNavigatorObserver.onRoutesChanged = _schedulePresentationSync;
    _syncNotificationHandler();
    ref.listenManual(resolveCurrentScreenProvider, (previous, next) {
      if (next != RoomScreen.disconnected) {
        _dismissedForDisconnect = false;
      } else {
        _dismissSessionPresentation();
      }
    });
    ref.listenManual(
      currentSessionEventProvider.select((event) => event?.ended ?? false),
      (previous, next) {
        if (next) _dismissSessionPresentation();
      },
    );
    ref.listenManual(roomStatusProvider, (previous, next) {
      if (next == RoomStatus.ended) _dismissSessionPresentation();
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant SessionPanels oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previouslyOwned =
        oldWidget.directInboxOnly || oldWidget.enableDirectNotifications;
    if (previouslyOwned && !_ownsDirectNotifications) {
      _dismissDirectNotifications();
    } else if (!previouslyOwned && _ownsDirectNotifications) {
      _initializeDirectNotificationOwner();
    }
    _syncNotificationHandler();
  }

  bool get _canHandleSessionNotifications =>
      widget.session != null &&
      (_handlingLeaveRequest ||
          widget.connectionState == RoomConnectionState.connecting ||
          widget.connectionState == RoomConnectionState.connected);

  void _openSessionChat() {
    ref
        .read(sessionDirectChatProvider(widget.sessionSlug).notifier)
        .clearConversation();
    ref.read(sessionPresentationProvider.notifier).openDirectChat();
  }

  void _syncNotificationHandler() {
    final nextSlug = _canHandleSessionNotifications ? widget.sessionSlug : null;
    final previousSlug = _registeredNotificationSessionSlug;
    if (previousSlug == nextSlug) return;
    if (previousSlug != null) {
      TotemRouter.instance.clearActiveSessionNotificationHandlerForSession(
        previousSlug,
        _handleActiveSessionNotification,
      );
    }
    _registeredNotificationSessionSlug = nextSlug;
    if (previousSlug != null) {
      TotemRouter.instance.clearActiveSessionChatHandlerForSession(
        previousSlug,
        _openSessionChat,
      );
    }
    if (nextSlug != null) {
      TotemRouter.instance.setActiveSessionNotificationHandlerForSession(
        nextSlug,
        _handleActiveSessionNotification,
      );
      TotemRouter.instance.setActiveSessionChatHandlerForSession(
        nextSlug,
        _openSessionChat,
      );
    }
  }

  @override
  void deactivate() {
    WidgetsBinding.instance.removeObserver(this);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    WidgetsBinding.instance.addObserver(this);
  }

  int _presentationTier(Size size) => size.shortestSide <= 600
      ? 0
      : size.width >= sessionSidePanelDockMinWidth
      ? 2
      : 1;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    if (!resumed) {
      _directNotificationController.dismissAll(immediate: true);
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final view = View.of(context);
    final tier = _presentationTier(view.physicalSize / view.devicePixelRatio);
    if (_lastViewportTier != null && tier != _lastViewportTier) {
      _resizeDismissal = ref.read(sessionPresentationProvider);
      // Metrics arrive before layout. Remove incompatible popup routes before
      // they can lay out in a different presentation tier.
      _syncPresentation();
    }
    _lastViewportTier = tier;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _roomNavigatorObserver.onRoutesChanged = null;
    final registeredSlug = _registeredNotificationSessionSlug;
    if (registeredSlug != null) {
      TotemRouter.instance.clearActiveSessionNotificationHandlerForSession(
        registeredSlug,
        _handleActiveSessionNotification,
      );
      TotemRouter.instance.clearActiveSessionChatHandlerForSession(
        registeredSlug,
        _openSessionChat,
      );
    }
    _registeredNotificationSessionSlug = null;
    _directNotificationController.dispose();
    super.dispose();
  }

  void _dismissDirectNotifications() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _directNotificationController.dismissAll(immediate: true);
    });
  }

  void _initializeDirectNotificationOwner() {
    final accountSlug = ref.read(authControllerProvider).user?.slug.value;
    if (_directNotificationAccountSlug != accountSlug) {
      _directNotificationAccountSlug = accountSlug;
      _seenDirectMessageIds.clear();
    }
    _directInboxInitialized = false;
    if (accountSlug == null) return;

    final inbox = ref.read(inboxUnreadProvider(accountSlug));
    if (inbox.page == 0 ||
        inbox.loading ||
        inbox.loadingMore ||
        inbox.error != null) {
      return;
    }
    for (final item in inbox.items) {
      final message = item.lastMessage;
      if (message != null) {
        _rememberDirectMessage('direct:${item.id}:${message.id}');
      }
    }
    _directInboxInitialized = true;
  }

  void _handleDirectNotificationAccountChange(String? accountSlug) {
    if (_directNotificationAccountSlug == accountSlug) return;
    _directNotificationAccountSlug = accountSlug;
    _seenDirectMessageIds.clear();
    _directInboxInitialized = false;
    _dismissDirectNotifications();
  }

  void _listenForDirectMessages(String? accountSlug) {
    if (!_ownsDirectNotifications || accountSlug == null) return;

    ref.listen(inboxUnreadProvider(accountSlug), (previous, next) {
      if (!mounted ||
          !_ownsDirectNotifications ||
          _directNotificationAccountSlug != accountSlug ||
          next.loading ||
          next.loadingMore ||
          next.error != null) {
        return;
      }
      if (!_directInboxInitialized) {
        _directInboxInitialized = true;
        for (final item in next.items) {
          final message = item.lastMessage;
          if (message != null) {
            _rememberDirectMessage('direct:${item.id}:${message.id}');
          }
        }
        return;
      }

      final presentation = ref.read(sessionPresentationProvider);
      final directChat = ref.read(
        sessionDirectChatProvider(widget.sessionSlug),
      );
      final visibleConversationId =
          presentation.panel == SessionPanel.chat && presentation.directChatMode
          ? directChat.conversationId
          : null;
      final localSlug = ref.read(authControllerProvider).user?.slug.value;
      for (final item in next.items) {
        final message = item.lastMessage;
        if (message == null || !item.isUnread) continue;
        final messageKey = 'direct:${item.id}:${message.id}';
        if (_seenDirectMessageIds.contains(messageKey) || !_appResumed) {
          continue;
        }
        _rememberDirectMessage(messageKey);
        if (message.senderId == localSlug || visibleConversationId == item.id) {
          continue;
        }
        _directNotificationController.showTimed(
          context,
          icon: TotemIcons.chat,
          title: 'New direct message from ${item.peer.name}',
          message: message.text ?? '',
          onTap: () {
            if (!_ownsDirectNotifications ||
                _directNotificationAccountSlug != accountSlug ||
                ref.read(authControllerProvider).user?.slug.value !=
                    accountSlug) {
              return;
            }
            ref
                .read(sessionDirectChatProvider(widget.sessionSlug).notifier)
                .selectConversation(item.id);
            ref
                .read(sessionPresentationProvider.notifier)
                .rememberDirectConversation(accountSlug, item.id);
            ref.read(sessionPresentationProvider.notifier).openDirectChat();
          },
        );
      }
    });
  }

  void _rememberDirectMessage(String messageKey) {
    _seenDirectMessageIds.add(messageKey);
    if (_seenDirectMessageIds.length > 256) {
      _seenDirectMessageIds.remove(_seenDirectMessageIds.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ownsDirectNotifications) {
      final accountSlug = ref.watch(
        authControllerProvider.select((auth) => auth.user?.slug.value),
      );
      ref.listen(
        authControllerProvider.select((auth) => auth.user?.slug.value),
        (previous, next) => _handleDirectNotificationAccountChange(next),
      );
      _listenForDirectMessages(accountSlug);
    }
    final session = widget.session;
    final connectionState = widget.connectionState;
    final roomStatus = widget.roomStatus;
    if (session == null || connectionState == null || roomStatus == null) {
      if (!widget.directInboxOnly) {
        _lastDocked = null;
        return widget.child;
      }

      final desired = ref.watch(
        sessionPresentationProvider.select((state) => state.panel),
      );
      _renderedPanel = desired == SessionPanel.chat
          ? SessionPanel.chat
          : SessionPanel.none;
      final docked = shouldDockSessionChat(context);
      ref.listen(sessionPresentationProvider, (previous, next) {
        _schedulePresentationSync();
      });
      ref.listen(
        authControllerProvider.select((auth) => auth.user?.slug.value),
        (previousAccount, nextAccount) {
          if (previousAccount != nextAccount &&
              ref.read(sessionPresentationProvider).panel ==
                  SessionPanel.chat) {
            ref
                .read(sessionPresentationProvider.notifier)
                .closePanel(expectedPanel: SessionPanel.chat);
          }
        },
      );
      if (_lastDocked != docked) {
        _lastDocked = docked;
        _schedulePresentationSync();
      }

      return SessionNavigatorScope(
        navigatorKey: _roomNavigatorKey,
        child: SessionKeyboardShortcuts(
          navigatorKey: _roomNavigatorKey,
          onEscape: () => docked && closeDockedSessionPanel(ref),
          child: RoomBackground(
            status: RoomStatus.waitingRoom,
            child: Navigator(
              key: _roomNavigatorKey,
              observers: [_roomNavigatorObserver],
              clipBehavior: Clip.none,
              onDidRemovePage: (page) {},
              pages: [
                MaterialPage(
                  child: Stack(
                    children: [
                      Positioned.fill(child: widget.child),
                      if (docked &&
                          !_roomNavigatorObserver.panelRoutes.any(
                            (route) => route.isActive,
                          ))
                        _DockedSessionPanels(
                          sessionSlug: widget.sessionSlug,
                          panel: _renderedPanel,
                          keeperSlug: widget.directInboxKeeperSlug,
                          isKeeper: widget.directInboxIsKeeper,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final desired = ref.watch(
      sessionPresentationProvider.select((s) => s.panel),
    );
    _promptSaving = false;
    if (desired == SessionPanel.prompts ||
        _renderedPanel == SessionPanel.prompts) {
      final prompts = sessionPromptsControllerProvider(widget.sessionSlug);
      _promptSaving = ref.watch(prompts.select((state) => state.mutating));
      ref.listen(
        prompts.select((state) => state.mutating),
        (_, _) => _schedulePresentationSync(),
      );
    }
    // Changing presentation tier dismisses the current popup. Close it
    // rather than silently opening a different kind of overlay.
    final tier = _presentationTier(MediaQuery.sizeOf(context));
    if (_lastViewportTier != null && tier != _lastViewportTier) {
      _resizeDismissal = ref.read(sessionPresentationProvider);
      _schedulePresentationSync();
    }
    _lastViewportTier = tier;
    final blocked = _hasChildRoute || _promptSaving;
    if (!blocked) _renderedPanel = desired;
    final dockChatSlot = blocked
        ? (_lastDocked ?? shouldDockSessionChat(context))
        : shouldDockSessionChat(context);
    ref.listen(sessionPresentationProvider, (previous, next) {
      _schedulePresentationSync();
    });
    // Losing the keeper role closes keeper-only panels.
    ref.listen(isCurrentUserKeeperProvider, (previous, next) {
      _schedulePresentationSync();
    });
    if (_lastDocked != dockChatSlot) {
      _lastDocked = dockChatSlot;
      _schedulePresentationSync();
    }

    return SessionNavigatorScope(
      navigatorKey: _roomNavigatorKey,
      child: SessionAdmissionOverlay(
        sessionSlug: widget.sessionSlug,
        child: SessionKeyboardShortcuts(
          navigatorKey: _roomNavigatorKey,
          onEscape: () =>
              shouldDockSessionChat(context) && closeDockedSessionPanel(ref),
          enableEmojiReactions: widget.enableEmojiReactions,
          child: RoomBackground(
            status: roomStatus,
            child: Navigator(
              key: _roomNavigatorKey,
              observers: [_roomNavigatorObserver],
              clipBehavior: Clip.none,
              onDidRemovePage: (page) {},
              pages: [
                MaterialPage(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: PopScope(
                            canPop: false,
                            onPopInvokedWithResult: (didPop, result) async {
                              if (!didPop) {
                                await _handleBackNavigation(
                                  session,
                                  connectionState,
                                );
                              }
                            },
                            // Read before the docked panel.
                            child: Semantics(
                              container: true,
                              explicitChildNodes: true,
                              sortKey: const OrdinalSortKey(0),
                              // Escape from a focused room control. A focused
                              // popup handles it first.
                              child: Focus(
                                canRequestFocus: false,
                                skipTraversal: true,
                                onKeyEvent: (node, event) {
                                  if (event is KeyDownEvent &&
                                      event.logicalKey ==
                                          LogicalKeyboardKey.escape &&
                                      shouldDockSessionChat(context) &&
                                      closeDockedSessionPanel(ref)) {
                                    return KeyEventResult.handled;
                                  }
                                  return KeyEventResult.ignored;
                                },
                                child: widget.child,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Overlay(key: EmojiReactions.emojiOverlayKey),
                        ),
                      ),
                      // The panel floats over the full-width room, inside the
                      // page so the room's dialogs, menus and notifications
                      // draw over it and their barriers block it. Kept
                      // mounted while closed for its exit animation.
                      if (dockChatSlot &&
                          !_roomNavigatorObserver.panelRoutes.any(
                            (route) => route.isActive,
                          ))
                        _DockedSessionPanels(
                          sessionSlug: widget.sessionSlug,
                          panel: _renderedPanel,
                          keeperSlug: widget.directInboxKeeperSlug,
                          isKeeper: widget.directInboxIsKeeper,
                        ),
                      if (widget.orientationBuilder case final builder?)
                        builder(context, dockChatSlot),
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

  void _schedulePresentationSync() {
    if (_presentationSyncScheduled) return;
    _presentationSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _presentationSyncScheduled = false;
      if (!mounted || (widget.session == null && !widget.directInboxOnly)) {
        return;
      }
      // Read live values — a prior frame's captured flag/layout can be stale
      // (e.g. room-entry invalidate clearing the keepAlive flag).
      setState(() {});
      _syncPresentation();
    });
  }

  void _syncPresentation() {
    final resize = _resizeDismissal;
    if (resize != null) {
      // Keep an in-flight save mounted until its owner finishes the mutation.
      if (_promptSaving && !_dismissedForDisconnect) return;
      _resizeDismissal = null;
      if (ref.read(sessionPresentationProvider).revision == resize.revision) {
        _presentationGeneration++;
        _overlayPresenting = false;
        ref
            .read(sessionPresentationProvider.notifier)
            .closePanel(expectedRevision: resize.revision);
        _renderedPanel = SessionPanel.none;
        _removePanelRoutes(handover: false);
        _schedulePresentationSync();
        return;
      }
    }
    if ((_hasChildRoute || _promptSaving) && !_dismissedForDisconnect) {
      return;
    }
    final selected = ref.read(sessionPresentationProvider).panel;
    if (widget.directInboxOnly &&
        selected != SessionPanel.none &&
        selected != SessionPanel.chat) {
      _renderedPanel = SessionPanel.none;
      return;
    }
    if (selected.keeperOnly && !ref.read(isCurrentUserKeeperProvider)) {
      ref
          .read(sessionPresentationProvider.notifier)
          .closePanel(expectedPanel: selected);
      _removePanelRoutes(handover: true);
      return;
    }
    final chatOpen = selected != SessionPanel.none;
    final dockChatSlot = shouldDockSessionChat(context);
    final wantOverlay = chatOpen && !dockChatSlot;
    final hasOverlayRoute = _roomNavigatorObserver.panelRoutes.any(
      (route) => route.isActive,
    );

    if (hasOverlayRoute && _presentedPanel != selected) {
      _removePanelRoutes(handover: true);
      _schedulePresentationSync();
      return;
    }
    if (wantOverlay && !hasOverlayRoute && !_overlayPresenting) {
      unawaited(_presentOverlayPanel());
      return;
    }

    if (!wantOverlay && hasOverlayRoute) {
      // Hand over to the dock when chat stays open across a widen; otherwise
      // the flag was cleared and the overlay should go with it.
      _removePanelRoutes(handover: chatOpen && dockChatSlot);
    }
  }

  Future<void> _presentOverlayPanel() async {
    final navContext = _roomNavigatorKey.currentContext;
    if (navContext == null || _overlayPresenting) return;

    final selection = ref.read(sessionPresentationProvider);
    if (selection.panel.keeperOnly && !ref.read(isCurrentUserKeeperProvider)) {
      ref
          .read(sessionPresentationProvider.notifier)
          .closePanel(expectedPanel: selection.panel);
      return;
    }
    _presentedPanel = selection.panel;
    final generation = ++_presentationGeneration;
    _overlayPresenting = true;
    try {
      switch (selection.panel) {
        case SessionPanel.chat:
          await showSessionChat(
            navContext,
            sessionSlug: widget.sessionSlug,
            keeperSlug: widget.directInboxKeeperSlug,
            isKeeper: widget.directInboxIsKeeper,
          );
        case SessionPanel.prompts:
          await presentSessionPrompts(
            navContext,
            useDrawer: true,
            sessionSlug: widget.sessionSlug,
          );
        case SessionPanel.admission:
          await presentSessionAdmission(navContext);
        case SessionPanel.reorder:
          await presentParticipantReorder(navContext);
        case SessionPanel.banned:
          await presentBannedParticipants(navContext);
        case SessionPanel.declined:
          await presentDeclinedParticipants(navContext);
        case SessionPanel.none:
          break;
      }
    } finally {
      // A layout handover (or a newer present) supersedes this call.
      if (generation == _presentationGeneration) {
        _overlayPresenting = false;
        // User dismissed the sheet/drawer (swipe, barrier, or close).
        if (mounted) {
          ref
              .read(sessionPresentationProvider.notifier)
              .closePanel(
                expectedPanel: selection.panel,
                expectedRevision: selection.revision,
              );
        }
      }
    }
  }

  void _removePanelRoutes({
    required bool handover,
    bool preserveExitConfirmation = false,
  }) {
    final navigator = _roomNavigatorKey.currentState;
    if (navigator == null) return;

    final routes =
        List<Route<dynamic>>.of(
          handover
              ? _roomNavigatorObserver.panelRoutes
              : _roomNavigatorObserver.transientRoutes,
        ).where((route) {
          return !preserveExitConfirmation ||
              route.settings.name != sessionExitConfirmationRouteName;
        }).toList();
    if (routes.isEmpty) return;

    // Invalidate any in-flight showSessionChat before removing routes so a
    // handover cannot leave presenting=true if removeRoute does not complete
    // that future, and so a later dismiss finally cannot clear the open flag.
    if (handover) {
      _presentationGeneration++;
      _overlayPresenting = false;
    }

    for (final route in routes.reversed) {
      if (!route.isActive) continue;
      // Instant removal on layout handover avoids a brief dual-panel flash
      // while a pop animation and the dock slide run together. Instant on
      // flag-clear too — SessionChatPanel also pops itself when the flag
      // goes false, so this is usually a no-op cleanup.
      navigator.removeRoute(route);
    }
    if (mounted) setState(() {});
  }

  void _dismissSessionPresentation() {
    if (_dismissedForDisconnect) return;
    _dismissedForDisconnect = true;
    _presentationGeneration++;
    _overlayPresenting = false;
    ref.read(sessionPresentationProvider.notifier).closePanel();
    _removePanelRoutes(handover: false, preserveExitConfirmation: true);
    final navigator = _roomNavigatorKey.currentState;
    for (final route in List<Route<dynamic>>.of(
      _roomNavigatorObserver.transientRoutes,
    ).reversed) {
      if (route.isActive &&
          route.settings.name != sessionExitConfirmationRouteName) {
        navigator?.removeRoute(route);
      }
    }
  }

  Future<bool> _handleActiveSessionNotification() async {
    if (_handlingLeaveRequest || !mounted) return false;
    final session = widget.session;
    if (session == null) return false;
    _handlingLeaveRequest = true;
    try {
      final action = await MoreOptions.showLeaveDialog(
        _roomNavigatorKey.currentContext ?? context,
      );
      if (!mounted ||
          action == null ||
          widget.session != session ||
          widget.sessionSlug != _registeredNotificationSessionSlug) {
        return false;
      }
      await session.leave();
      return true;
    } finally {
      _handlingLeaveRequest = false;
      if (mounted) _syncNotificationHandler();
    }
  }

  Future<void> _handleBackNavigation(
    SessionController session,
    RoomConnectionState connectionState,
  ) async {
    // Checks if there is any other route above the first route.
    //   This route would be a modal sheet or a dialog.
    final navigator = _roomNavigatorKey.currentState;
    if (navigator?.canPop() ?? false) {
      navigator?.pop();
      return;
    }

    // Back closes a docked panel before offering to leave.
    if (shouldDockSessionChat(context) && closeDockedSessionPanel(ref)) {
      return;
    }

    // If there is no other route above the first route, the user is
    // trying to leave the session.

    // If the session is not connected or connecting, leave the session.
    if (connectionState != RoomConnectionState.connecting &&
        connectionState != RoomConnectionState.connected) {
      TotemRouter.instance.popOrHome(context);
      return;
    }

    // If the session is connected, show a dialog to confirm the action.
    final action = await MoreOptions.showLeaveDialog(
      _roomNavigatorKey.currentContext ?? context,
    );
    if (mounted && action != null) {
      await session.leave();
      if (!mounted) return;
      TotemRouter.instance.popOrHome(context);
    }
  }
}
