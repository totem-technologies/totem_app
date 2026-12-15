import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';
import 'package:totem_core/features/sessions/repositories/session_command_backend.dart';
import 'package:totem_core/features/sessions/services/session_keeper_presence.dart';
import 'package:totem_core/features/sessions/services/session_moderation_service.dart';
import 'package:totem_core/features/sessions/services/session_turn_service.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

part 'session_keeper_controller.g.dart';

/// Compatibility facade and composition boundary. Services own feature logic.
@riverpod
class SessionKeeperController extends _$SessionKeeperController {
  static const keeperDisconnectionTimeout = Duration(minutes: 3);
  late SessionTurnService _turns;
  late SessionModerationService _moderation;
  SessionKeeperPresence? _presence;

  void handleModerationPacket(SessionTransportPacket packet) =>
      _moderation.receive(packet);

  @override
  void build(SessionController session) {
    final backend = SessionCommandBackend(ref, session.options.sessionSlug);
    bool Function() captureValidity() {
      final attempt = ref.read(sessionRuntimeProvider(session)).activeAttempt;
      return () => ref.mounted && (attempt?.isCurrent ?? false);
    }

    final devices = ref.read(sessionDeviceControllerProvider(session).notifier);
    _turns = SessionTurnService(
      backend: backend,
      state: () => session.state,
      localIdentity: () =>
          ref.read(sessionRuntimeProvider(session)).transport?.localIdentity,
      isKeeper: session.isCurrentUserKeeper,
      applyState: session.applyRoomState,
      disableMicrophone: devices.disableMicrophone,
      enableMicrophone: () => devices.turnOn(MediaKind.microphone),
      microphoneRevision: () => ref
          .read(sessionDeviceControllerProvider(session))
          .microphoneIntentRevision,
      microphoneDesired: () => true,
      microphoneEnabled: () => ref
          .read(sessionDeviceControllerProvider(session))
          .isMicrophoneEnabled,
      flagMicrophoneProblem: () =>
          devices.flagNeedsAttention(MediaKind.microphone),
      captureValidity: captureValidity,
    );
    _moderation = SessionModerationService(
      backend: backend,
      state: () => session.state,
      isKeeper: session.isCurrentUserKeeper,
      transport: () => ref.read(sessionRuntimeProvider(session)).transport,
      applyState: session.applyRoomState,
      prepareRemoval: ref
          .read(sessionRuntimeProvider(session))
          .admission!
          .prepareRemoval,
      markRemoved: session.markParticipantRemoved,
      leave: session.disconnectFromRoom,
      onError: (error, stack) => ErrorHandler.logError(
        error,
        stackTrace: stack,
        message: 'Session moderation failed',
      ),
      captureValidity: captureValidity,
    );
    _presence = SessionKeeperPresence(
      mute: devices.disableMicrophone,
      leave: session.disconnectFromRoom,
      onError: (error, stack) => ErrorHandler.logError(
        error,
        stackTrace: stack,
        message: 'Keeper presence operation failed',
      ),
    );
    ref.onDispose(() {
      _turns.dispose();
      _moderation.dispose();
      _presence?.dispose();
    });
  }

  void onKeeperDisconnected(RoomStatus status) =>
      _presence!.disconnected(status);
  void onKeeperConnected() => _presence!.connected();
  Future<void> onKeeperDisconnectedTimeout() => _presence!.expired();
  void disposePresenceTracking() => _presence?.cancel();
  Future<void> passTotem({String? customPrompt, int? sessionPromptId}) => _turns
      .passTotem(customPrompt: customPrompt, sessionPromptId: sessionPromptId);
  Future<void> silenceIfNoLongerSpeaking() =>
      _turns.silenceIfNoLongerSpeaking();
  Future<void> acceptTotem() async {
    await _turns.acceptTotem();
  }

  Future<void> reorder(List<String> order) => _turns.reorder(order);
  Future<void> forcePassTotem() => _turns.forcePassTotem();
  Future<void> setPrompt({
    String? customPrompt,
    int? sessionPromptId,
    bool clearPrompt = false,
  }) => _turns.setPrompt(
    customPrompt: customPrompt,
    sessionPromptId: sessionPromptId,
    clearPrompt: clearPrompt,
  );
  // Legacy dialog callbacks still accept bool: failure now propagates instead
  // of silently returning false. The domain service has a void/exception API.
  Future<bool> startSession({String? prompt}) async {
    await _turns.start(prompt: prompt);
    return true;
  }

  Future<bool> endSession() async {
    await _turns.end();
    return true;
  }

  Future<void> removeParticipant(String identity) =>
      _moderation.removeParticipant(identity);
  Future<void> banParticipant(String identity) =>
      _moderation.banParticipant(identity);
  Future<void> unbanParticipant(String identity) =>
      _moderation.unbanParticipant(identity);
  Future<void> muteParticipant(String identity) =>
      _moderation.muteParticipant(identity);
  Future<void> disableParticipantCamera(String identity) =>
      _moderation.disableParticipantCamera(identity);
  Future<void> muteEveryone() => _moderation.muteEveryone();
}
