import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' hide SessionOptions;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:totem_core/core/api/api_client/api_client.dart'
    show
        AdmissionView,
        AdmissionViewState,
        ApiError,
        ErrorCode,
        JoinResponse,
        RoomErrorResponse;
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/permissions/media_permission_controller.dart';
import 'package:totem_core/features/permissions/policy.dart';
import 'package:totem_core/features/sessions/admission/server_participant_admission.dart';
import 'package:totem_core/features/sessions/controllers/core/join_media_owner.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/livekit_server_admission_connection.dart';
import 'package:totem_core/features/sessions/media/session_transport_compatibility.dart'
    as compatibility;
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart'
    as session_repository
    show
        cancelAdmission,
        getMyAdmission,
        isTerminalSessionJoinError,
        sessionTokenProvider;

part 'pre_join_flow_controller.g.dart';

@riverpod
class PreJoinFlowController extends _$PreJoinFlowController {
  @override
  PreJoinFlowState build(String sessionSlug) {
    ref.onDispose(() {
      _cancelRequested = true;
      ++_admissionAttempt;
      _tokenlessPollTimer?.cancel();
      _tokenlessExpiryTimer?.cancel();
      unawaited(() async {
        try {
          await _admissionSetup;
        } catch (_) {
          // The request handles setup errors; disposal still owns the room.
        } finally {
          try {
            await _cancelWaitingAdmission();
          } finally {
            await _cleanupAdmission();
          }
        }
      }());
    });
    return const PreJoinFlowState();
  }

  Room? _admissionRoom;
  ServerParticipantAdmission? _serverAdmission;
  StreamSubscription<AdmissionStatus>? _serverAdmissionSubscription;
  Future<void>? _admissionSetup;
  Future<void>? _admissionCleanup;
  Future<PreJoinJoinOutcome>? _activeJoin;
  ServerParticipantAdmission? _sessionAdmission;

  bool _returningToPreJoin = false;
  bool _cancelRequested = false;
  AdmissionView? _tokenlessAdmissionView;

  Timer? _tokenlessPollTimer;
  Timer? _tokenlessExpiryTimer;
  Future<void>? _tokenlessRefresh;
  int _tokenlessPollAttempts = 0;
  int _admissionAttempt = 0;
  int? _handledAdmissionAttempt;

  bool _isCurrent(int attempt) =>
      ref.mounted && !_cancelRequested && attempt == _admissionAttempt;

  @visibleForTesting
  DateTime now() => DateTime.now();

  @visibleForTesting
  Room createAdmissionRoom() {
    final preferences = ref
        .read(preJoinMediaControllerProvider(sessionSlug))
        .preferences;
    return Room(
      roomOptions: SessionController.sessionRoomOptions(
        cameraOptions: preferences.cameraOptions,
        speakerEnabled: preferences.isSpeakerOn,
      ),
    );
  }

  @visibleForTesting
  Future<void> connectAdmissionRoom(Room room, String token) => room.connect(
    AppConfig.instance.liveKitUrl,
    token,
    connectOptions: compatibility.sessionConnectOptions(autoSubscribe: false),
  );

  Future<PreJoinJoinOutcome> requestJoin({
    bool replaceExistingSession = false,
  }) async {
    if (state.phase != PreJoinFlowPhase.idle ||
        state.admissionStatus == AdmissionStatus.denied ||
        state.admissionStatus == AdmissionStatus.expired ||
        state.admissionStatus == AdmissionStatus.ended ||
        session_repository.isTerminalSessionJoinError(state.error)) {
      return PreJoinJoinOutcome.ignored;
    }

    state = state.copyWith(
      phase: PreJoinFlowPhase.joining,
      clearError: true,
      clearAdmissionStatus: true,
    );
    _cancelRequested = false;
    _tokenlessAdmissionView = null;
    _tokenlessPollTimer?.cancel();
    _tokenlessExpiryTimer?.cancel();
    _tokenlessPollAttempts = 0;
    final attempt = ++_admissionAttempt;
    _admissionSetup = null;

    try {
      final response = await ref.refresh(
        session_repository.sessionTokenProvider(sessionSlug).future,
      );
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      if (response.isAlreadyPresent && !replaceExistingSession) {
        state = state.copyWith(phase: PreJoinFlowPhase.idle);
        return PreJoinJoinOutcome.confirmationRequired;
      }
      final readiness = await _currentJoinReadiness(attempt);
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      if (readiness != JoinReadiness.ready) {
        state = state.copyWith(phase: PreJoinFlowPhase.idle);
        return PreJoinJoinOutcome.microphoneNeeded;
      }

      final serverState = response.admission;
      if (serverState.state.isUnknown ||
          serverState.state == AdmissionViewState.blocked ||
          serverState.state == AdmissionViewState.closed) {
        throw StateError('Server admission is unavailable or unsupported');
      }
      _admissionSetup = _startServerAdmission(response, attempt);
      await _admissionSetup;
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      final admission = _serverAdmission;
      if (admission == null) return PreJoinJoinOutcome.ignored;
      if (admission.status != AdmissionStatus.pending) {
        unawaited(
          _handleServerAdmissionStatus(
            admission.status,
            response.token,
            attempt,
            admission,
          ),
        );
      }
      return PreJoinJoinOutcome.pending;
    } catch (caughtError, caughtStackTrace) {
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      if (caughtError case ApiError(
        error: RoomErrorResponse(code: ErrorCode.waitingFull),
      )) {
        try {
          final view = await session_repository.getMyAdmission(
            ref.read(apiServiceProvider),
            sessionSlug: sessionSlug,
          );
          if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
          await _updateTokenlessAdmission(view, attempt);
          if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
          return PreJoinJoinOutcome.pending;
        } catch (recoveryError, recoveryStackTrace) {
          if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
          ErrorHandler.logError(
            recoveryError,
            stackTrace: recoveryStackTrace,
            message: 'Failed to recover waiting admission',
          );
        }
      }
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      final error = caughtError;
      final stackTrace = caughtStackTrace;
      try {
        await _cleanupAdmission();
      } catch (cleanupError, cleanupStackTrace) {
        ErrorHandler.logError(
          cleanupError,
          stackTrace: cleanupStackTrace,
          message: 'Failed to close admission room',
        );
      }
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      if (session_repository.isTerminalSessionJoinError(error)) {
        try {
          await ref
              .read(preJoinMediaControllerProvider(sessionSlug).notifier)
              .releaseForTerminalOutcome();
        } catch (releaseError, releaseStackTrace) {
          ErrorHandler.logError(
            releaseError,
            stackTrace: releaseStackTrace,
            message: 'Failed to release preview after terminal join error',
          );
        }
      }
      if (_isCurrent(attempt)) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.idle,
          clearSessionOptions: true,
          error: error,
        );
      }
      if (!session_repository.isTerminalSessionJoinError(error)) {
        ErrorHandler.logError(
          error,
          stackTrace: stackTrace,
          message: 'Failed to request session admission',
        );
      }
      return PreJoinJoinOutcome.retryableFailure;
    }
  }

  @visibleForTesting
  ServerParticipantAdmission createServerAdmission(
    Room room,
    JoinResponse initial,
  ) => ServerParticipantAdmission(
    apiService: ref.read(apiServiceProvider),
    sessionSlug: sessionSlug,
    connection: LiveKitServerAdmissionConnection(room),
    initial: initial,
    now: now,
  );

  Future<void> _startServerAdmission(JoinResponse initial, int attempt) async {
    if (!_isCurrent(attempt)) return;
    final token = initial.token;
    final room = createAdmissionRoom();
    _admissionRoom = room;
    final admission = createServerAdmission(room, initial);
    _serverAdmission = admission;
    _serverAdmissionSubscription = admission.changes.listen((status) {
      if (status == AdmissionStatus.pending) {
        if (_isCurrent(attempt)) {
          state = state.copyWith(
            phase: PreJoinFlowPhase.pending,
            admissionStatus: status,
          );
        }
      } else {
        unawaited(
          _handleServerAdmissionStatus(status, token, attempt, admission),
        );
      }
    });
    final trace = developer.TimelineTask()
      ..start('session_admission_room_connect');
    try {
      await connectAdmissionRoom(room, token);
    } finally {
      trace.finish();
    }
    if (!_isCurrent(attempt)) return;
    await admission.start();
    if (_isCurrent(attempt) && admission.status == AdmissionStatus.pending) {
      state = state.copyWith(
        phase: PreJoinFlowPhase.pending,
        admissionStatus: AdmissionStatus.pending,
      );
    }
  }

  Future<void> _handleServerAdmissionStatus(
    AdmissionStatus status,
    String token,
    int attempt,
    ServerParticipantAdmission admission,
  ) async {
    try {
      await _admissionSetup;
    } catch (_) {
      return;
    }
    if (!_isCurrent(attempt) ||
        !identical(_serverAdmission, admission) ||
        admission.status != status ||
        _handledAdmissionAttempt == attempt) {
      return;
    }
    _handledAdmissionAttempt = attempt;
    try {
      if (status == AdmissionStatus.approved) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.joining,
          admissionStatus: status,
        );
        await _serverAdmissionSubscription?.cancel();
        if (!_isCurrent(attempt) || !identical(_serverAdmission, admission)) {
          return;
        }
        _serverAdmissionSubscription = null;
        _serverAdmission = null;
        final room = await _takeAdmissionRoom();
        if (room == null) {
          await admission.dispose();
          return;
        }
        if (!_isCurrent(attempt)) {
          await admission.dispose();
          await _closeAdmissionRoom(room);
          return;
        }
        final join = _joinWithToken(
          token,
          admissionRoom: room,
          serverAdmission: admission,
          attempt: attempt,
        );
        _activeJoin = join;
        try {
          await join;
        } finally {
          if (identical(_activeJoin, join)) _activeJoin = null;
        }
        return;
      }
      if (status == AdmissionStatus.denied ||
          status == AdmissionStatus.expired ||
          status == AdmissionStatus.ended ||
          status == AdmissionStatus.cancelled ||
          status == AdmissionStatus.failed) {
        try {
          await _cleanupAdmission();
        } finally {
          if (_isCurrent(attempt) && status != AdmissionStatus.failed) {
            await ref
                .read(preJoinMediaControllerProvider(sessionSlug).notifier)
                .releaseForTerminalOutcome();
          }
        }
        if (_isCurrent(attempt)) {
          state = state.copyWith(
            phase: PreJoinFlowPhase.idle,
            admissionStatus: status,
            error: status == AdmissionStatus.failed ? admission.error : null,
          );
        }
      }
    } catch (error, stackTrace) {
      await admission.dispose();
      if (_isCurrent(attempt)) {
        state = state.copyWith(phase: PreJoinFlowPhase.idle, error: error);
      }
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to handle server admission',
      );
    }
  }

  Future<void> returnToPreJoin() async {
    if (_returningToPreJoin) return;
    final options = state.sessionOptions;
    if (options == null) return;
    final attempt = _admissionAttempt;
    _returningToPreJoin = true;
    try {
      await _activeJoin;
      if (!_isCurrent(attempt) ||
          !identical(state.sessionOptions, options) ||
          state.phase != PreJoinFlowPhase.joined) {
        return;
      }
      final session = ref.read(sessionControllerProvider(options).notifier);
      final admission = _sessionAdmission;
      if (admission != null) {
        await _resetAfterFailedJoin(session, attempt, admission);
      }
    } finally {
      _returningToPreJoin = false;
    }
  }

  Future<void> _cancelWaitingAdmission() async {
    final tokenlessView = _tokenlessAdmissionView;
    if (tokenlessView?.state == AdmissionViewState.waiting) {
      final requestId = tokenlessView!.requestId.value;
      if (requestId == null || requestId.isEmpty) {
        throw StateError('No admission request ID is available to cancel');
      }
      await session_repository.cancelAdmission(
        ref.read(apiServiceProvider),
        sessionSlug: sessionSlug,
        requestId: requestId,
      );
      return;
    }
    final admission = _serverAdmission;
    if (admission?.snapshot?.state == AdmissionViewState.waiting) {
      await admission!.cancel();
    }
  }

  Future<void> refreshAdmission() async {
    final attempt = _admissionAttempt;
    if (state.phase != PreJoinFlowPhase.pending) return;
    if (_tokenlessAdmissionView != null) {
      _tokenlessPollTimer?.cancel();
      _tokenlessPollAttempts = 0;
      await _refreshTokenlessAdmission(attempt);
      return;
    }
    final admission = _serverAdmission;
    if (admission != null) await admission.refresh();
  }

  void _scheduleTokenlessPoll(int attempt) {
    _tokenlessPollTimer?.cancel();
    if (!_isCurrent(attempt) ||
        _tokenlessAdmissionView == null ||
        _tokenlessPollAttempts >= 5) {
      return;
    }
    final delay = Duration(seconds: 2 << _tokenlessPollAttempts++);
    _tokenlessPollTimer = Timer(delay, () {
      _tokenlessPollTimer = null;
      unawaited(_refreshTokenlessAdmission(attempt));
    });
  }

  Future<void> _refreshTokenlessAdmission(int attempt) {
    final current = _tokenlessRefresh;
    if (current != null) return current;
    final refresh = _performTokenlessRefresh(attempt);
    _tokenlessRefresh = refresh;
    return refresh.whenComplete(() {
      if (identical(_tokenlessRefresh, refresh)) _tokenlessRefresh = null;
    });
  }

  Future<void> _performTokenlessRefresh(int attempt) async {
    if (!_isCurrent(attempt) || _tokenlessAdmissionView == null) return;
    try {
      final view = await session_repository.getMyAdmission(
        ref.read(apiServiceProvider),
        sessionSlug: sessionSlug,
      );
      if (!_isCurrent(attempt) || _tokenlessAdmissionView == null) return;
      await _updateTokenlessAdmission(view, attempt);
    } catch (error, stackTrace) {
      if (!_isCurrent(attempt)) return;
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to refresh tokenless admission',
      );
      _scheduleTokenlessPoll(attempt);
    }
  }

  Future<void> _updateTokenlessAdmission(
    AdmissionView view,
    int attempt,
  ) async {
    if (!_isCurrent(attempt)) return;
    if (view.expiresAt.value case final expiresAt?
        when !expiresAt.isAfter(now())) {
      await _finishTokenlessAdmission(attempt, AdmissionStatus.expired);
      return;
    }
    switch (view.state) {
      case AdmissionViewState.waiting:
        _tokenlessAdmissionView = view;

        _scheduleTokenlessExpiry(attempt, view);
        state = state.copyWith(
          phase: PreJoinFlowPhase.pending,
          admissionStatus: AdmissionStatus.pending,
          clearError: true,
        );
        _scheduleTokenlessPoll(attempt);
      case AdmissionViewState.admitted:
        await _finishTokenlessAdmission(attempt, AdmissionStatus.approved);
      case AdmissionViewState.blocked:
        await _finishTokenlessAdmission(attempt, AdmissionStatus.denied);
      case AdmissionViewState.closed:
        await _finishTokenlessAdmission(
          attempt,
          view.reason.value == 'cancelled'
              ? AdmissionStatus.cancelled
              : AdmissionStatus.ended,
        );
      case AdmissionViewState.notWaiting:
        await _finishTokenlessAdmission(attempt, switch (view.reason.value) {
          'expired' => AdmissionStatus.expired,
          'cancelled' => AdmissionStatus.cancelled,
          'declined' || 'revoked' => AdmissionStatus.denied,
          _ => AdmissionStatus.failed,
        });
      default:
        _tokenlessAdmissionView = view;
        _scheduleTokenlessPoll(attempt);
    }
  }

  void _scheduleTokenlessExpiry(int attempt, AdmissionView view) {
    _tokenlessExpiryTimer?.cancel();
    final expiresAt = view.expiresAt.value;
    if (expiresAt == null) return;
    final remaining = expiresAt.difference(now());
    if (remaining <= Duration.zero) {
      unawaited(_finishTokenlessAdmission(attempt, AdmissionStatus.expired));
      return;
    }
    _tokenlessExpiryTimer = Timer(remaining, () {
      _tokenlessExpiryTimer = null;
      if (_isCurrent(attempt) &&
          _tokenlessAdmissionView?.expiresAt.value == expiresAt) {
        unawaited(_finishTokenlessAdmission(attempt, AdmissionStatus.expired));
      }
    });
  }

  Future<void> _finishTokenlessAdmission(
    int attempt,
    AdmissionStatus status,
  ) async {
    _tokenlessPollTimer?.cancel();
    _tokenlessPollTimer = null;
    _tokenlessExpiryTimer?.cancel();
    _tokenlessExpiryTimer = null;
    _tokenlessAdmissionView = null;
    if (!_isCurrent(attempt)) return;
    if (status != AdmissionStatus.approved) {
      await ref
          .read(preJoinMediaControllerProvider(sessionSlug).notifier)
          .releaseForTerminalOutcome();
    }
    if (!_isCurrent(attempt)) return;
    state = state.copyWith(
      phase: PreJoinFlowPhase.idle,
      admissionStatus: status,
      clearError: true,
    );
  }

  Future<void> cancelAdmission() async {
    if (state.phase == PreJoinFlowPhase.joined ||
        (state.phase == PreJoinFlowPhase.idle &&
            _admissionRoom == null &&
            _admissionCleanup == null &&
            _tokenlessAdmissionView == null)) {
      return;
    }
    _cancelRequested = true;
    _tokenlessPollTimer?.cancel();
    _tokenlessPollTimer = null;
    _tokenlessExpiryTimer?.cancel();
    _tokenlessExpiryTimer = null;
    final attempt = ++_admissionAttempt;
    final setup = _admissionSetup;
    try {
      await _activeJoin;
      try {
        await setup;
        if (attempt == _admissionAttempt) await _cancelWaitingAdmission();
      } finally {
        if (attempt == _admissionAttempt) await _cleanupAdmission();
      }
      if (ref.mounted && attempt == _admissionAttempt) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.idle,
          admissionStatus: AdmissionStatus.cancelled,
        );
      }
    } catch (error, stackTrace) {
      if (ref.mounted && attempt == _admissionAttempt) {
        state = state.copyWith(phase: PreJoinFlowPhase.idle, error: error);
      }
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to cancel admission',
      );
    }
  }

  Future<void> _cleanupAdmission() =>
      _admissionCleanup ??= _disposeAdmission().whenComplete(() {
        _admissionCleanup = null;
      });

  Future<Room?> _takeAdmissionRoom() async {
    final room = _admissionRoom;
    if (room == null) return null;
    _admissionRoom = null;
    try {
      await _cleanupAdmission();
      return room;
    } catch (_) {
      await _closeAdmissionRoom(room);
      rethrow;
    }
  }

  Future<void> _closeAdmissionRoom(Room room) async {
    try {
      await room.disconnect();
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to disconnect admission room',
      );
    }
    try {
      await room.dispose();
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to dispose admission room',
      );
    }
  }

  Future<void> _disposeAdmission() async {
    _tokenlessPollTimer?.cancel();
    _tokenlessPollTimer = null;
    _tokenlessExpiryTimer?.cancel();
    _tokenlessExpiryTimer = null;
    _tokenlessAdmissionView = null;
    final serverSubscription = _serverAdmissionSubscription;
    final serverAdmission = _serverAdmission;
    final room = _admissionRoom;
    _serverAdmissionSubscription = null;
    _serverAdmission = null;
    _admissionRoom = null;
    try {
      await serverSubscription?.cancel();
      await serverAdmission?.dispose();
    } finally {
      if (room != null) await _closeAdmissionRoom(room);
    }
  }

  Future<JoinReadiness> _currentJoinReadiness(int attempt) async {
    await ref
        .read(preJoinMediaControllerProvider(sessionSlug).notifier)
        .settled();
    if (!_isCurrent(attempt)) return JoinReadiness.checking;
    final media = ref.read(preJoinMediaControllerProvider(sessionSlug));
    return joinReadiness(
      permissions: ref.read(mediaPermissionControllerProvider),
      microphoneProblem: media.microphone.problem,
      mediaSettled: media.initializationComplete,
    );
  }

  Future<PreJoinJoinOutcome> _joinWithToken(
    String token, {
    required Room admissionRoom,
    required ServerParticipantAdmission serverAdmission,
    required int attempt,
  }) async {
    if (!_isCurrent(attempt)) {
      await serverAdmission.dispose();
      await _closeAdmissionRoom(admissionRoom);
      return PreJoinJoinOutcome.ignored;
    }
    var roomTransferred = false;
    SessionController? session;
    SessionJoinMedia? joinMedia;
    var joinStarted = false;
    var mediaTransferred = false;
    void Function()? releaseSessionListener;
    try {
      final mediaController = ref.read(
        preJoinMediaControllerProvider(sessionSlug).notifier,
      );

      // Precache before transferring preview tracks so failure is retryable.
      await ref.read(sessionProvider(sessionSlug).future);
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      final readiness = await _currentJoinReadiness(attempt);
      if (!_isCurrent(attempt)) return PreJoinJoinOutcome.ignored;
      if (readiness != JoinReadiness.ready) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.idle,
          error: StateError(
            'Microphone access changed after approval. Please try joining again.',
          ),
        );
        return PreJoinJoinOutcome.microphoneNeeded;
      }

      joinMedia = await mediaController.takeForJoin();
      mediaTransferred = true;
      if (!_isCurrent(attempt)) {
        throw StateError('Pre-join flow closed before media handoff');
      }

      // Capture preferences after media initialization has settled. A failed or
      // revoked pre-join capture clears its preference, so an earlier snapshot
      // would incorrectly create a new camera after joining.
      final preferences = ref
          .read(preJoinMediaControllerProvider(sessionSlug))
          .preferences;
      final options = SessionOptions(
        sessionSlug: sessionSlug,
        token: token,
        cameraEnabled: preferences.isCameraOn,
        microphoneEnabled: preferences.isMicOn,
        speakerEnabled: preferences.isSpeakerOn,
        cameraOptions: preferences.cameraOptions,
      );
      state = state.copyWith(sessionOptions: options);

      // The session is now ready, so the join screen can render without adding
      // another loading transition.
      final subscription = ref.listen(
        sessionControllerProvider(options),
        (_, _) {},
      );
      releaseSessionListener = subscription.close;
      final currentSession = ref.read(
        sessionControllerProvider(options).notifier,
      );
      session = currentSession;
      _sessionAdmission = serverAdmission;

      joinStarted = true;
      roomTransferred = true;
      final result = await currentSession.activateConnectedRoom(
        room: admissionRoom,
        joinMedia: joinMedia,
        serverAdmission: serverAdmission,
      );
      if (!_isCurrent(attempt)) {
        await _resetAfterFailedJoin(currentSession, attempt, serverAdmission);
        return PreJoinJoinOutcome.ignored;
      }
      if (result == SessionJoinResult.retryableFailure ||
          result == SessionJoinResult.fatalFailure) {
        final failure = SessionJoinFailure(currentSession.lastJoinFailure);
        await _resetAfterFailedJoin(currentSession, attempt, serverAdmission);
        if (_isCurrent(attempt)) state = state.copyWith(error: failure);
        return PreJoinJoinOutcome.retryableFailure;
      }

      if (!_isCurrent(attempt)) {
        await _resetAfterFailedJoin(currentSession, attempt, serverAdmission);
        return PreJoinJoinOutcome.ignored;
      }

      if (!identical(currentSession.runtime.serverAdmission, serverAdmission)) {
        throw StateError('Session admission was superseded');
      }
      if (_isCurrent(attempt)) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.joined,
          admissionStatus: AdmissionStatus.approved,
          clearError: true,
        );
        // Keep the session alive until this flow is disposed, including the
        // frame before the room screen subscribes to the session.
        releaseSessionListener = null;
      }
      return PreJoinJoinOutcome.joined;
    } catch (error, stackTrace) {
      if (mediaTransferred && !joinStarted && joinMedia != null) {
        try {
          joinMedia.onBeforeDispose?.call();
        } catch (detachError, detachStackTrace) {
          ErrorHandler.logError(
            detachError,
            stackTrace: detachStackTrace,
            message: 'Failed to detach unclaimed preview media',
          );
        }
        await JoinMediaOwner().retain(joinMedia).dispose();
        if (_isCurrent(attempt)) {
          try {
            await ref
                .read(preJoinMediaControllerProvider(sessionSlug).notifier)
                .resetAfterFailedJoin();
          } catch (resetError, resetStackTrace) {
            ErrorHandler.logError(
              resetError,
              stackTrace: resetStackTrace,
              message: 'Failed to reset media after join failure',
            );
          }
          if (_isCurrent(attempt)) {
            state = state.copyWith(
              phase: PreJoinFlowPhase.idle,
              clearSessionOptions: true,
            );
          }
        }
      } else if (mediaTransferred && session != null) {
        try {
          await _resetAfterFailedJoin(session, attempt, serverAdmission);
        } catch (resetError, resetStackTrace) {
          ErrorHandler.logError(
            resetError,
            stackTrace: resetStackTrace,
            message: 'Failed to reset media after join failure',
          );
          if (_isCurrent(attempt)) {
            state = state.copyWith(
              phase: PreJoinFlowPhase.idle,
              clearSessionOptions: true,
            );
          }
        }
      } else if (_isCurrent(attempt)) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.idle,
          clearSessionOptions: true,
        );
      }
      if (_isCurrent(attempt)) {
        final status = serverAdmission.status;
        if (status == AdmissionStatus.denied ||
            status == AdmissionStatus.expired ||
            status == AdmissionStatus.ended ||
            status == AdmissionStatus.cancelled) {
          await ref
              .read(preJoinMediaControllerProvider(sessionSlug).notifier)
              .releaseForTerminalOutcome();
          if (_isCurrent(attempt)) {
            state = state.copyWith(admissionStatus: status);
          }
        }
        if (_isCurrent(attempt)) state = state.copyWith(error: error);
      }
      if (!session_repository.isTerminalSessionJoinError(error)) {
        ErrorHandler.logError(
          error,
          stackTrace: stackTrace,
          message: 'Failed to join session',
        );
      }
      return _isCurrent(attempt)
          ? PreJoinJoinOutcome.retryableFailure
          : PreJoinJoinOutcome.ignored;
    } finally {
      releaseSessionListener?.call();
      if (!roomTransferred) {
        await serverAdmission.dispose();
        await _closeAdmissionRoom(admissionRoom);
      }
    }
  }

  Future<void> _resetAfterFailedJoin(
    SessionController session,
    int attempt,
    ServerParticipantAdmission admission,
  ) async {
    if (!identical(session.runtime.serverAdmission, admission)) {
      if (_isCurrent(attempt)) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.idle,
          clearSessionOptions: true,
        );
      }
      return;
    }
    if (!_isCurrent(attempt)) {
      await session.resetAfterFailedJoin();
      return;
    }
    // Detach renderers first, then let LiveKit release the transferred capture.
    // Fresh tracks must still wait for teardown to avoid Safari dual-capture.
    ref
        .read(preJoinMediaControllerProvider(sessionSlug).notifier)
        .detachTransferredTracks();
    await session.resetAfterFailedJoin();
    if (!_isCurrent(attempt)) return;
    await ref
        .read(preJoinMediaControllerProvider(sessionSlug).notifier)
        .resetAfterFailedJoin();
    if (_isCurrent(attempt)) {
      state = state.copyWith(
        phase: PreJoinFlowPhase.idle,
        clearSessionOptions: true,
      );
    }
  }
}
