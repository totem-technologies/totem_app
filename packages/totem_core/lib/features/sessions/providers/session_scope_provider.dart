import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart'
    hide Session, SessionOptions;
import 'package:material_ui/material_ui.dart';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/consts.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_chat_provider.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';

export 'package:totem_core/features/sessions/controllers/core/session_controller.dart'
    show sessionRuntimeProvider;

part 'session_scope_provider.g.dart';

typedef SessionParticipantPresentation = ({
  bool hasSession,
  bool isKeeper,
  bool isSpeaking,
  RoomStatus? roomStatus,
});

typedef SessionParticipantLayout = ({
  List<ParticipantInfo> participants,
  List<String> talkingOrder,
  String speakingNow,
  String? nextSpeaker,
});

SessionParticipantPresentation sessionParticipantPresentation(
  SessionRoomState? session,
  String participantIdentity,
) {
  return (
    hasSession: session != null,
    isKeeper: session?.isKeeper(participantIdentity) ?? false,
    isSpeaking: participantIdentity == session?.speakingNow,
    roomStatus: session?.roomState.status,
  );
}

SessionParticipantLayout sessionParticipantLayout(SessionRoomState? session) {
  return (
    participants:
        session?.participants.participants ?? const <ParticipantInfo>[],
    talkingOrder: session?.roomState.talkingOrder ?? const <String>[],
    speakingNow: session?.speakingNow ?? '',
    nextSpeaker: session?.roomState.nextSpeaker.value,
  );
}

class SessionParticipantKeys {
  final Map<String, GlobalKey> _participantKeys = {};

  // Keyed by participant SID (not identity) so a rejoin — which produces
  // a new SID for the same identity — unmounts the old tile and remounts
  // a fresh one, forcing the video renderer to reallocate its surface.
  GlobalKey getKey(String participantSid) {
    return _participantKeys.putIfAbsent(participantSid, GlobalKey.new);
  }
}

@riverpod
SessionParticipantKeys sessionParticipantKeys(Ref ref) {
  ref.watch(sessionScopeProvider);
  return SessionParticipantKeys();
}

/// Provider that will be overridden at room scope.
/// Returns the current session options for the active room.
@Riverpod(keepAlive: true)
SessionOptions? sessionScope(Ref ref) => null;

/// Convenience provider to get the current session notifier.
@Riverpod(dependencies: [sessionScope])
SessionController? currentSession(Ref ref) {
  final options = ref.watch(sessionScopeProvider);
  if (options == null) return null;
  return ref.watch(sessionControllerProvider(options).notifier);
}

/// Convenience provider to get the current session state.
@Riverpod(dependencies: [sessionScope])
SessionRoomState? currentSessionState(Ref ref) {
  final options = ref.watch(sessionScopeProvider);
  if (options == null) return null;
  return ref.watch(sessionControllerProvider(options));
}

@Riverpod(dependencies: [currentSession, currentSessionState])
SessionRuntime? currentSessionRuntime(Ref ref) {
  ref.watch(currentSessionStateProvider);
  final controller = ref.watch(currentSessionProvider);
  return controller == null
      ? null
      : ref.watch(sessionRuntimeProvider(controller));
}

// ===== Granular Selectors =====
// These allow widgets to watch only specific fields, minimizing rebuilds.

/// The connection state of the current session.
@Riverpod(dependencies: [currentSessionState])
RoomConnectionState connectionState(Ref ref) {
  return ref.watch(
        currentSessionStateProvider.select((s) => s?.connection.state),
      ) ??
      RoomConnectionState.connecting;
}

/// Whether LiveKit is recovering a dropped connection for the current session.
@Riverpod(dependencies: [currentSessionState])
bool isSessionReconnecting(Ref ref) {
  return ref.watch(
    currentSessionStateProvider.select(
      (s) => s?.connection.isReconnecting ?? false,
    ),
  );
}

/// The high-level lifecycle phase for the current session.
@Riverpod(dependencies: [currentSessionState])
SessionPhase sessionPhase(Ref ref) {
  return ref.watch(
        currentSessionStateProvider.select((s) => s?.connection.phase),
      ) ??
      SessionPhase.connecting;
}

/// The current session error, if any.
@Riverpod(dependencies: [currentSessionState])
RoomError? sessionError(Ref ref) {
  return ref.watch(
    currentSessionStateProvider.select((s) => s?.connection.error),
  );
}

/// The current session status (waiting, started, ended).
@Riverpod(dependencies: [currentSessionState])
RoomStatus roomStatus(Ref ref) {
  return ref.watch(
        currentSessionStateProvider.select((s) => s?.roomState.status),
      ) ??
      RoomStatus.waitingRoom;
}

/// The current totem status (none, accepted, passing).
@Riverpod(dependencies: [currentSessionState])
TurnState turnState(Ref ref) {
  return ref.watch(
        currentSessionStateProvider.select((s) => s?.roomState.turnState),
      ) ??
      TurnState.idle;
}

@Riverpod(
  dependencies: [currentSession, connectionState, currentSessionRuntime],
)
String? localParticipantIdentity(Ref ref) {
  ref.watch(connectionStateProvider);
  return ref.watch(currentSessionRuntimeProvider)?.transport?.localIdentity;
}

@Riverpod(dependencies: [currentSessionState, localParticipantIdentity])
RoomScreen? resolveCurrentScreen(Ref ref) {
  final route = ref.watch(
    currentSessionStateProvider.select(
      (state) => state == null
          ? null
          : (
              connection: state.connection,
              roomStatus: state.roomState.status,
              turnState: state.roomState.turnState,
              speakingNow: state.speakingNow,
              nextSpeaker: state.roomState.nextSpeaker.value,
            ),
    ),
  );
  if (route == null) return null;

  switch (route.connection.state) {
    case RoomConnectionState.connecting:
      return RoomScreen.loading;
    case RoomConnectionState.error:
      return RoomScreen.error;
    case RoomConnectionState.disconnected:
      final error = route.connection.error;
      final isTransientJoinDisconnect =
          route.roomStatus == RoomStatus.waitingRoom &&
          route.connection.wasJoining &&
          ((error is RoomDisconnectionError &&
                  isTransientJoinDisconnectReason(error.reason)) ||
              error == null);

      if (isTransientJoinDisconnect ||
          route.connection.phase == SessionPhase.idle) {
        return RoomScreen.loading;
      }
      return RoomScreen.disconnected;
    case RoomConnectionState.connected:
      if (route.roomStatus == RoomStatus.ended) {
        return RoomScreen.disconnected;
      }
      if (route.roomStatus == RoomStatus.waitingRoom) {
        return RoomScreen.listening;
      }

      final localIdentity = ref.watch(localParticipantIdentityProvider);
      if (localIdentity == null) return RoomScreen.disconnected;

      if (route.turnState == TurnState.passing &&
          route.nextSpeaker == localIdentity) {
        return RoomScreen.receiving;
      }

      return route.speakingNow == localIdentity
          ? RoomScreen.speaking
          : RoomScreen.listening;
  }
}

/// Read-only presentation projection of the session admission roster.
///
/// Before a client receives a roster, only the room state's keeper is visible.
/// The Keeper remains visible while authoritative recovery is unavailable.
@Riverpod(
  dependencies: [
    sessionScope,
    keeperIdentity,
    currentSession,
    currentSessionRuntime,
  ],
)
class AdmittedSessionParticipantIdentities
    extends _$AdmittedSessionParticipantIdentities {
  @override
  Set<String> build() {
    ref.watch(sessionScopeProvider);
    final keeperIdentity = ref.watch(keeperIdentityProvider);
    final candidate = ref.watch(currentSessionRuntimeProvider)?.admission;
    final service = candidate?.mounted == true ? candidate : null;
    void changed() {
      if (ref.mounted) {
        state = _withKeeper(service?.admittedIdentities ?? const []);
      }
    }

    service?.addListener(changed);
    ref.onDispose(() => service?.removeListener(changed));
    return Set.unmodifiable({?keeperIdentity, ...?service?.admittedIdentities});
  }

  @visibleForTesting
  void update(Iterable<String> identities) {
    state = _withKeeper(identities);
  }

  Set<String> _withKeeper(Iterable<String> identities) {
    final keeperIdentity = ref.read(keeperIdentityProvider);
    return Set.unmodifiable({?keeperIdentity, ...identities});
  }
}

/// Filters participant presentation against the room-scoped admitted roster.
/// RoomState itself remains authoritative and unchanged.
@Riverpod(
  dependencies: [currentSessionState, AdmittedSessionParticipantIdentities],
)
SessionParticipantLayout visibleSessionParticipantLayout(Ref ref) {
  final layout = ref.watch(
    currentSessionStateProvider.select(sessionParticipantLayout),
  );
  final admitted = ref.watch(admittedSessionParticipantIdentitiesProvider);
  final isAdmitted = admitted.contains;
  return (
    participants: layout.participants
        .where((participant) => isAdmitted(participant.identity))
        .toList(),
    talkingOrder: layout.talkingOrder.where(isAdmitted).toList(),
    speakingNow: isAdmitted(layout.speakingNow) ? layout.speakingNow : '',
    nextSpeaker: switch (layout.nextSpeaker) {
      final identity? when isAdmitted(identity) => identity,
      _ => null,
    },
  );
}

/// The list of participants shown in the session.
@Riverpod(dependencies: [visibleSessionParticipantLayout])
List<ParticipantInfo> sessionParticipants(Ref ref) {
  return ref.watch(visibleSessionParticipantLayoutProvider).participants;
}

/// The local participant, once connected.
@Riverpod(dependencies: [currentSessionState])
ParticipantInfo? localParticipantInfo(Ref ref) {
  return ref.watch(
    currentSessionStateProvider.select(
      (s) => s?.participantsList.where((p) => p.isLocal).firstOrNull,
    ),
  );
}

/// Current session error as a LiveKitError, if applicable.
@Riverpod(dependencies: [sessionError])
LiveKitException? sessionLivekitError(Ref ref) {
  final error = ref.watch(sessionErrorProvider);
  if (error is RoomLiveKitError) {
    return error.exception;
  }
  return null;
}

/// Current session error as a DisconnectionError, if applicable.
@Riverpod(dependencies: [sessionError])
DisconnectReason? disconnectionReason(Ref ref) {
  final error = ref.watch(sessionErrorProvider);
  if (error is RoomDisconnectionError) {
    return error.reason;
  }
  return null;
}

/// Whether the keeper is currently disconnected.
@Riverpod(dependencies: [currentSessionState])
bool hasKeeperDisconnected(Ref ref) {
  return ref.watch(
        currentSessionStateProvider.select((s) => s?.hasKeeper == false),
      ) ??
      false;
}

/// All chat messages, projected from their session-owned service.
@Riverpod(dependencies: [currentSession])
List<SessionChatMessage> sessionMessages(Ref ref) {
  final session = ref.watch(currentSessionProvider);
  return session == null
      ? const []
      : ref.watch(sessionChatMessagesProvider(session)).value ?? const [];
}

/// Messages visible in a single chat thread.
@Riverpod(dependencies: [sessionMessages])
List<SessionChatMessage> sessionThreadMessages(
  Ref ref,
  ({String? localIdentity, String? threadTarget}) thread,
) {
  return ref
      .watch(sessionMessagesProvider)
      .where(
        (message) => message.belongsToThread(
          localIdentity: thread.localIdentity,
          threadTarget: thread.threadTarget,
        ),
      )
      .toList(growable: false);
}

/// The room's right-hand side panel. All but [chat] are keeper-only.
enum SessionPanel {
  none,
  chat,
  prompts,
  admission,
  reorder,
  banned,
  declined;

  bool get keeperOnly => this != none && this != chat;
}

/// Immutable intent for one panel. Routes remain owned by SessionPanels.
class SessionPresentationState {
  const SessionPresentationState({
    this.panel = SessionPanel.none,
    this.revision = 0,
    this.busy = false,
  });
  final SessionPanel panel;
  final int revision;

  /// Whether [panel] is finishing work that must not be interrupted, such as
  /// a save. Escape and back leave a busy panel open.
  final bool busy;
}

void _setSessionChatVisibility(
  Ref ref, {
  required bool visible,
  required String? thread,
}) {
  final chat = _sessionChat(ref);
  chat?.setChatVisibility(visible: visible, thread: thread);
}

void _selectSessionChatThread(Ref ref, String? thread) {
  _sessionChat(ref)?.selectVisibleThread(thread);
}

SessionChatService? _sessionChat(Ref ref) {
  final session = ref.read(currentSessionProvider);
  return session == null
      ? null
      : ref.read(sessionRuntimeProvider(session)).chat;
}

@Riverpod(dependencies: [sessionScope, currentSession, SessionChatThreadTarget])
class SessionPresentation extends _$SessionPresentation {
  @override
  SessionPresentationState build() {
    ref.watch(sessionScopeProvider);
    final keepAlive = ref.keepAlive();
    ref.onDispose(keepAlive.close);
    return const SessionPresentationState();
  }

  void openPanel(SessionPanel panel) {
    if (state.panel == panel) return;
    final session = ref.read(currentSessionProvider);
    if (session != null) {
      _setSessionChatVisibility(
        ref,
        visible: panel == SessionPanel.chat,
        thread: panel == SessionPanel.chat
            ? ref.read(sessionChatThreadTargetProvider)
            : null,
      );
    }
    state = SessionPresentationState(
      panel: panel,
      revision: state.revision + 1,
    );
  }

  /// Marks [panel] busy or idle while it is the selected panel.
  void setBusy(SessionPanel panel, {required bool busy}) {
    if (!ref.mounted || state.panel != panel || state.busy == busy) return;
    state = SessionPresentationState(
      panel: panel,
      revision: state.revision,
      busy: busy,
    );
  }

  void closePanel({SessionPanel? expectedPanel, int? expectedRevision}) {
    if (expectedPanel != null && state.panel != expectedPanel) return;
    if (expectedRevision != null && state.revision != expectedRevision) return;
    openPanel(SessionPanel.none);
  }

  void togglePanel(SessionPanel panel) =>
      state.panel == panel ? closePanel() : openPanel(panel);
}

@Riverpod(dependencies: [SessionPresentation])
bool sessionChatSelected(Ref ref) => ref.watch(
  sessionPresentationProvider.select((s) => s.panel == SessionPanel.chat),
);
@Riverpod(dependencies: [SessionPresentation])
bool sessionPromptsSelected(Ref ref) => ref.watch(
  sessionPresentationProvider.select((s) => s.panel == SessionPanel.prompts),
);
@Riverpod(dependencies: [SessionPresentation])
bool sessionAdmissionSelected(Ref ref) => ref.watch(
  sessionPresentationProvider.select((s) => s.panel == SessionPanel.admission),
);

String? sessionChatLocalIdentity({
  required String? roomIdentity,
  required String? userSlug,
  required String? userEmail,
}) {
  if (roomIdentity != null && roomIdentity.isNotEmpty) return roomIdentity;
  return userSlug ?? userEmail;
}

String? sessionChatKeeperIdentity({
  required String? roomKeeper,
  required String? spaceAuthor,
}) {
  if (roomKeeper != null && roomKeeper.isNotEmpty) return roomKeeper;
  if (spaceAuthor != null && spaceAuthor.isNotEmpty) return spaceAuthor;
  return null;
}

String? sessionChatTwoPersonPeer(
  List<ParticipantInfo> participants,
  String? localIdentity,
  String? keeperIdentity,
) {
  if (participants.length != 2 ||
      localIdentity == null ||
      keeperIdentity == null ||
      !participants.any(
        (participant) => participant.identity == localIdentity,
      ) ||
      !participants.any(
        (participant) => participant.identity == keeperIdentity,
      )) {
    return null;
  }
  return participants
      .where((participant) => participant.identity != localIdentity)
      .singleOrNull
      ?.identity;
}

/// Current in-call thread. Null is the Everyone group thread.
///
/// Scoped alongside [SessionPresentation]; a thread target from a previous circle
/// names a keeper who isn't in this one, and every send would be rejected.
@Riverpod(
  dependencies: [
    sessionScope,
    currentSession,
    sessionParticipants,
    localParticipantIdentity,
    keeperIdentity,
    currentSessionEvent,
    sessionMessages,
  ],
)
class SessionChatThreadTarget extends _$SessionChatThreadTarget {
  @override
  String? build() {
    ref.watch(sessionScopeProvider);
    ref.listen(sessionParticipantsProvider, (_, _) => _reconcile());
    ref.listen(localParticipantIdentityProvider, (_, _) => _reconcile());
    ref.listen(
      authControllerProvider.select((auth) => auth.user),
      (_, _) => _reconcile(),
    );
    ref.listen(keeperIdentityProvider, (_, _) => _reconcile());
    ref.listen(
      currentSessionEventProvider.select(
        (event) => event?.space.author.slug.value,
      ),
      (_, _) => _reconcile(),
    );
    final peer = _peer();
    _automaticTarget = peer;
    _explicitEveryonePeer = null;
    return peer;
  }

  String? _automaticTarget;
  String? _explicitEveryonePeer;

  String? _peer() {
    final user = ref.read(authControllerProvider).user;
    final localIdentity = sessionChatLocalIdentity(
      roomIdentity: ref.read(localParticipantIdentityProvider),
      userSlug: user?.slug.value,
      userEmail: user?.email,
    );
    return sessionChatTwoPersonPeer(
      ref.read(sessionParticipantsProvider),
      localIdentity,
      sessionChatKeeperIdentity(
        roomKeeper: ref.read(keeperIdentityProvider),
        spaceAuthor: ref
            .read(currentSessionEventProvider)
            ?.space
            .author
            .slug
            .value,
      ),
    );
  }

  void _reconcile() {
    final peer = _peer();
    if (peer != null &&
        state != peer &&
        !(state == null && _explicitEveryonePeer == peer)) {
      _selectAutomatically(peer);
    } else if (peer == null &&
        _automaticTarget != null &&
        state == _automaticTarget) {
      selectThread(null);
    }
  }

  /// Selects a thread. Null is the Everyone thread.
  void selectThread(String? identity) {
    final peer = _peer();
    if (peer != null &&
        identity != peer &&
        !(identity == null &&
            ref
                .read(sessionMessagesProvider)
                .any((message) => message.isEveryoneThread))) {
      _selectAutomatically(peer);
      return;
    }
    _automaticTarget = null;
    _explicitEveryonePeer = identity == null ? peer : null;
    state = identity;
    _selectSessionChatThread(ref, identity);
  }

  void _selectAutomatically(String identity) {
    _explicitEveryonePeer = null;
    _automaticTarget = identity;
    state = identity;
    _selectSessionChatThread(ref, identity);
  }
}

/// Threads with incoming messages the user has not viewed in the session.
@Riverpod(dependencies: [currentSession, sessionChatUnreadSnapshots])
class SessionChatUnreadThreads extends _$SessionChatUnreadThreads {
  @override
  Set<String?> build() {
    final session = ref.watch(currentSessionProvider);
    if (session == null) return const {};
    final chat = ref.watch(sessionRuntimeProvider(session)).chat;
    if (chat == null) return const {};
    final snapshots = ref.watch(sessionChatUnreadSnapshotsProvider(session));
    return Set.unmodifiable(snapshots.value ?? chat.unreadThreads);
  }

  void markUnread(String? thread, {SessionChatMessage? message}) {
    _sessionChat(ref)?.markUnread(thread, message: message);
  }

  void markRead(String? thread) => _sessionChat(ref)?.markRead(thread);
}

/// Most recently unread thread, including the Everyone thread when selected.
@Riverpod(dependencies: [SessionChatUnreadThreads])
({String? thread})? latestUnreadSessionChatThread(Ref ref) {
  final unread = ref.watch(sessionChatUnreadThreadsProvider);
  return unread.isEmpty ? null : (thread: unread.last);
}

/// Last chat message if available.
@Riverpod(dependencies: [sessionMessages])
SessionChatMessage? lastSessionMessage(Ref ref) {
  final messages = ref.watch(sessionMessagesProvider);
  return messages.isEmpty ? null : messages.last;
}

/// Current round prompt projected by the server from its SessionPrompt record.
@Riverpod(dependencies: [currentSessionState])
String? currentSessionPrompt(Ref ref) {
  return ref.watch(
    currentSessionStateProvider.select((s) => s?.roomState.roundMessage.value),
  );
}

@Riverpod(dependencies: [currentSessionState])
String? keeperIdentity(Ref ref) {
  return ref.watch(
    currentSessionStateProvider.select((s) => s?.roomState.keeper),
  );
}

@Riverpod(dependencies: [visibleSessionParticipantLayout])
String speakingNowIdentity(Ref ref) {
  return ref.watch(visibleSessionParticipantLayoutProvider).speakingNow;
}

@Riverpod(dependencies: [visibleSessionParticipantLayout])
String? nextSpeakerIdentity(Ref ref) {
  return ref.watch(visibleSessionParticipantLayoutProvider).nextSpeaker;
}

/// Whether the keeper participant is currently present in the room.
@Riverpod(dependencies: [currentSessionState])
bool hasKeeper(Ref ref) {
  return ref.watch(currentSessionStateProvider.select((s) => s?.hasKeeper)) ??
      false;
}

/// Participant currently featured in the room layout.
@Riverpod(
  dependencies: [
    currentSessionState,
    visibleSessionParticipantLayout,
    keeperIdentity,
  ],
)
ParticipantInfo? featuredParticipant(Ref ref) {
  final layout = ref.watch(visibleSessionParticipantLayoutProvider);
  final roomStatus = ref.watch(
    currentSessionStateProvider.select((state) => state?.roomState.status),
  );
  final keeper = ref.watch(keeperIdentityProvider);
  final hasVisibleKeeper = layout.participants.any(
    (participant) => participant.identity == keeper,
  );
  if (layout.participants.isEmpty ||
      (roomStatus == RoomStatus.waitingRoom && !hasVisibleKeeper)) {
    return null;
  }
  return layout.participants.firstWhereOrNull(
        (participant) => participant.identity == layout.speakingNow,
      ) ??
      layout.participants.firstWhereOrNull(
        (participant) => participant.identity == keeper,
      );
}

/// The wall-clock time when the current featured turn began.
/// Null while no speaker is featured.
@Riverpod(dependencies: [currentSessionState])
DateTime? featuredTurnStartTime(Ref ref) {
  return ref.watch(
    currentSessionStateProvider.select(
      (s) =>
          s != null &&
              s.connection.state == RoomConnectionState.connected &&
              s.connection.phase == SessionPhase.connected &&
              s.roomState.status == RoomStatus.active &&
              s.speakingNow.isNotEmpty
          ? s.turnStartedAt
          : null,
    ),
  );
}

/// Participant expected to speak next.
@Riverpod(dependencies: [visibleSessionParticipantLayout])
ParticipantInfo? speakingNextParticipant(Ref ref) {
  final layout = ref.watch(visibleSessionParticipantLayoutProvider);
  final nextSpeaker = layout.nextSpeaker;
  if (nextSpeaker == null) return null;
  return layout.participants.firstWhereOrNull(
    (participant) => participant.identity == nextSpeaker,
  );
}

/// Active session payload.
@Riverpod(dependencies: [currentSession, currentSessionRuntime])
SessionDetailSchema? currentSessionEvent(Ref ref) {
  return ref.watch(currentSessionRuntimeProvider)?.session;
}

/// Whether the signed-in user is keeper for the current session.
@Riverpod(dependencies: [currentSession, keeperIdentity])
bool isCurrentUserKeeper(Ref ref) {
  ref.watch(keeperIdentityProvider);
  return ref.watch(currentSessionProvider)?.isCurrentUserKeeper() ?? false;
}

/// Whether it's the current user's turn to speak.
@Riverpod(dependencies: [localParticipantIdentity, speakingNowIdentity])
bool isMyTurn(Ref ref) {
  final localIdentity = ref.watch(localParticipantIdentityProvider);
  return localIdentity != null &&
      localIdentity == ref.watch(speakingNowIdentityProvider);
}

/// Whether the current user is next to speak.
@Riverpod(dependencies: [localParticipantIdentity, nextSpeakerIdentity])
bool amNextSpeaker(Ref ref) {
  final localIdentity = ref.watch(localParticipantIdentityProvider);
  return localIdentity != null &&
      localIdentity == ref.watch(nextSpeakerIdentityProvider);
}

enum SelfViewPosition { start, end }

class SelfViewState {
  const SelfViewState({required this.enabled, required this.position});

  final bool enabled;
  final SelfViewPosition position;

  SelfViewState copyWith({bool? enabled, SelfViewPosition? position}) {
    return SelfViewState(
      enabled: enabled ?? this.enabled,
      position: position ?? this.position,
    );
  }
}

@Riverpod(keepAlive: true)
class SelfViewSettings extends _$SelfViewSettings {
  bool _userTouchedEnabled = false;
  bool _userTouchedPosition = false;

  @override
  SelfViewState build() {
    Future.microtask(loadPrefs);
    return const SelfViewState(enabled: false, position: SelfViewPosition.end);
  }

  @visibleForTesting
  Future<void> loadPrefs({SharedPreferences? prefs}) async {
    try {
      final effectivePrefs = prefs ?? await SharedPreferences.getInstance();

      final storedEnabled = effectivePrefs.getBool(
        AppConsts.storageSelfViewEnabledKey,
      );
      final storedPosition = effectivePrefs.getString(
        AppConsts.storageSelfViewPositionKey,
      );

      bool newEnabled = state.enabled;
      if (storedEnabled != null && !_userTouchedEnabled) {
        newEnabled = storedEnabled;
      }

      SelfViewPosition newPosition = state.position;
      if (storedPosition != null && !_userTouchedPosition) {
        newPosition = SelfViewPosition.values.byName(storedPosition);
      }

      state = state.copyWith(enabled: newEnabled, position: newPosition);
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to load self-view settings',
      );
    }
  }

  void setEnabled(bool value, {SharedPreferences? prefs}) {
    _userTouchedEnabled = true;
    state = state.copyWith(enabled: value);
    _persistEnabled(value, prefs: prefs);
  }

  Future<void> _persistEnabled(bool value, {SharedPreferences? prefs}) async {
    try {
      final effectivePrefs = prefs ?? await SharedPreferences.getInstance();
      await effectivePrefs.setBool(AppConsts.storageSelfViewEnabledKey, value);
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to persist self-view enabled preference',
      );
    }
  }

  void setPosition(SelfViewPosition position, {SharedPreferences? prefs}) {
    if (position == state.position) return;
    _userTouchedPosition = true;
    state = state.copyWith(position: position);
    _persistPosition(position, prefs: prefs);
  }

  Future<void> _persistPosition(
    SelfViewPosition position, {
    SharedPreferences? prefs,
  }) async {
    try {
      final effectivePrefs = prefs ?? await SharedPreferences.getInstance();
      await effectivePrefs.setString(
        AppConsts.storageSelfViewPositionKey,
        position.name,
      );
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to persist self-view position preference',
      );
    }
  }
}
