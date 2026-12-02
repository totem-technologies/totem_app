import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/permissions/media_permission_controller.dart';
import 'package:totem_core/features/permissions/policy.dart';
import 'package:totem_core/features/sessions/admission/participant_admission.dart';
import 'package:totem_core/features/sessions/controllers/core/join_media_owner.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/session_transport_factory_provider.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

part 'pre_join_flow_controller.g.dart';

@riverpod
class PreJoinFlowController extends _$PreJoinFlowController {
  @override
  PreJoinFlowState build(String sessionSlug) {
    ref.onDispose(() {
      ++_generation;
      // A remounted flow can reuse a server waiting request. Only an explicit
      // Leave may cancel it; disposal releases the resources owned here.
      unawaited(_release());
    });
    return const PreJoinFlowState();
  }

  int _generation = 0;
  SessionTransport? _connection;
  ParticipantAdmission? _admission;
  Future<void> Function()? _cancelRequest;

  bool _current(int generation) => ref.mounted && generation == _generation;

  Future<PreJoinJoinOutcome> requestJoin({
    bool replaceExistingSession = false,
  }) async {
    if (state.phase != PreJoinFlowPhase.idle ||
        state.admissionStatus == AdmissionStatus.denied ||
        state.admissionStatus == AdmissionStatus.expired ||
        state.admissionStatus == AdmissionStatus.ended ||
        isTerminalSessionJoinError(state.error)) {
      return PreJoinJoinOutcome.ignored;
    }

    final generation = ++_generation;
    state = state.copyWith(
      phase: PreJoinFlowPhase.joining,
      clearError: true,
      clearAdmissionStatus: true,
    );
    try {
      final repository = SessionRepository(ref);
      if (!await _mediaReady(generation)) {
        if (!_current(generation)) return PreJoinJoinOutcome.ignored;
        state = state.copyWith(phase: PreJoinFlowPhase.idle);
        return PreJoinJoinOutcome.microphoneNeeded;
      }
      // The details are precached by the preview and needed by SessionController.
      await ref.read(sessionProvider(sessionSlug).future);
      if (!_current(generation)) return PreJoinJoinOutcome.ignored;
      final response = await ref.refresh(
        sessionTokenProvider(sessionSlug).future,
      );
      if (!_current(generation)) return PreJoinJoinOutcome.ignored;
      final waitingId = response.admission.state == AdmissionViewState.waiting
          ? response.admission.requestId.value
          : null;
      if (response.isAlreadyPresent &&
          sessionSlug.isNotEmpty &&
          !replaceExistingSession) {
        state = state.copyWith(phase: PreJoinFlowPhase.idle);
        return PreJoinJoinOutcome.confirmationRequired;
      }
      if (waitingId != null) {
        _cancelRequest = () =>
            repository.cancelAdmission(sessionSlug, waitingId);
      }
      final options = _options(response.token);
      final connection = _connection = ref
          .read(sessionTransportFactoryProvider(options))
          .create();
      await connection.connect(AppConfig.instance.liveKitUrl, response.token);
      if (!_current(generation)) return PreJoinJoinOutcome.ignored;
      final admission = _admission = ParticipantAdmission(
        transport: connection,
        view: response.admission,
        load: () => repository.getMyAdmission(sessionSlug),
        synchronize: () => repository.syncAdmission(sessionSlug),
      );
      final outcome = admission.start();
      if (admission.status == AdmissionStatus.pending) {
        state = state.copyWith(
          phase: PreJoinFlowPhase.pending,
          admissionStatus: AdmissionStatus.pending,
        );
        unawaited(_finish(generation, response, admission, outcome));
        return PreJoinJoinOutcome.pending;
      }
      return await _finish(generation, response, admission, outcome);
    } catch (error, stack) {
      return await _fail(generation, error, stack);
    }
  }

  Future<PreJoinJoinOutcome> _finish(
    int generation,
    JoinResponse response,
    ParticipantAdmission admission,
    Future<AdmissionStatus> outcome,
  ) async {
    try {
      final status = await outcome;
      if (!_current(generation)) return PreJoinJoinOutcome.ignored;
      if (status != AdmissionStatus.approved) {
        await _release();
        if (!_current(generation)) return PreJoinJoinOutcome.ignored;
        if (status == AdmissionStatus.denied ||
            status == AdmissionStatus.expired ||
            status == AdmissionStatus.ended) {
          await _media.releaseForTerminalOutcome();
        }
        if (_current(generation)) {
          state = state.copyWith(
            phase: PreJoinFlowPhase.idle,
            admissionStatus: status,
            error: switch (status) {
              AdmissionStatus.declined => StateError(
                'The Keeper declined your request. You can request to join again.',
              ),
              AdmissionStatus.failed => StateError(
                'Waiting room connection was lost. Check your connection and try again.',
              ),
              _ => null,
            },
          );
        }
        return PreJoinJoinOutcome.retryableFailure;
      }
      _cancelRequest = null;
      final wasWaiting = state.phase == PreJoinFlowPhase.pending;
      state = state.copyWith(
        phase: PreJoinFlowPhase.joining,
        admissionStatus: wasWaiting ? AdmissionStatus.approved : null,
        isReturningParticipant:
            response.admission.state == AdmissionViewState.admitted ||
            response.isAlreadyPresent ||
            response.admission.reason.value == 'requires_reapproval',
      );
      if (!await _mediaReady(generation)) {
        if (!_current(generation)) return PreJoinJoinOutcome.ignored;
        await _release();
        if (_current(generation)) {
          state = state.copyWith(
            phase: PreJoinFlowPhase.idle,
            clearAdmissionStatus: true,
          );
        }
        return PreJoinJoinOutcome.microphoneNeeded;
      }
      final options = _options(response.token);
      final subscription = ref.listen(
        sessionControllerProvider(options),
        (_, _) {},
      );
      final session = ref.read(sessionControllerProvider(options).notifier);
      var joined = false;
      try {
        final media = await _media.takeForJoin();
        if (!_current(generation)) {
          media.onBeforeDispose?.call();
          await JoinMediaOwner().retain(media).dispose();
          return PreJoinJoinOutcome.ignored;
        }
        state = state.copyWith(sessionOptions: options);
        final lease = ConnectedSessionLease(_connection!);
        _connection = null;
        _admission = null;
        final result = await session.adoptConnectedSession(
          lease,
          joinMedia: media,
          participantAdmission: admission,
        );
        if (_current(generation) && result == SessionJoinResult.success) {
          joined = true;
          state = state.copyWith(phase: PreJoinFlowPhase.joined);
          return PreJoinJoinOutcome.joined;
        }
        final failure = SessionJoinFailure(session.lastJoinFailure);
        if (_current(generation)) _media.detachTransferredTracks();
        await session.resetAfterFailedJoin();
        if (!_current(generation)) return PreJoinJoinOutcome.ignored;
        await _media.resetAfterFailedJoin();
        if (!_current(generation)) return PreJoinJoinOutcome.ignored;
        throw failure;
      } finally {
        // Keep the session alive until the room screen subscribes next frame.
        if (!joined) subscription.close();
      }
    } catch (error, stack) {
      return await _fail(generation, error, stack);
    }
  }

  PreJoinMediaController get _media =>
      ref.read(preJoinMediaControllerProvider(sessionSlug).notifier);

  SessionOptions _options(String token) {
    final prefs = ref
        .read(preJoinMediaControllerProvider(sessionSlug))
        .preferences;
    return SessionOptions(
      sessionSlug: sessionSlug,
      token: token,
      cameraEnabled: prefs.isCameraOn,
      microphoneEnabled: prefs.isMicOn,
      speakerEnabled: prefs.isSpeakerOn,
      cameraOptions: prefs.cameraOptions,
    );
  }

  Future<bool> _mediaReady(int generation) async {
    await _media.settled();
    if (!_current(generation)) return false;
    final media = ref.read(preJoinMediaControllerProvider(sessionSlug));
    return joinReadiness(
          permissions: ref.read(mediaPermissionControllerProvider),
          microphoneProblem: media.microphone.problem,
          mediaSettled: media.initializationComplete,
        ) ==
        JoinReadiness.ready;
  }

  Future<PreJoinJoinOutcome> _fail(
    int generation,
    Object error,
    StackTrace stack,
  ) async {
    if (!_current(generation)) return PreJoinJoinOutcome.ignored;
    await _release();
    if (!_current(generation)) return PreJoinJoinOutcome.ignored;
    if (isTerminalSessionJoinError(error)) {
      await _media.releaseForTerminalOutcome();
    } else {
      ErrorHandler.logError(
        error,
        stackTrace: stack,
        message: 'Failed to enter session',
      );
    }
    if (_current(generation)) {
      state = state.copyWith(
        phase: PreJoinFlowPhase.idle,
        clearSessionOptions: true,
        error: error,
      );
    }
    return PreJoinJoinOutcome.retryableFailure;
  }

  Future<void> cancelAdmission() async {
    if (state.phase != PreJoinFlowPhase.pending) return;
    final cancellation = _cancel();
    final generation = _generation;
    final confirmed = await cancellation;
    if (_current(generation)) {
      state = state.copyWith(
        phase: PreJoinFlowPhase.idle,
        admissionStatus: confirmed ? AdmissionStatus.cancelled : null,
        clearAdmissionStatus: !confirmed,
      );
    }
  }

  Future<bool> _cancel() async {
    ++_generation;
    final cancel = _cancelRequest;
    final previewCleanup = _media.releaseForTerminalOutcome().catchError((
      Object error,
      StackTrace stack,
    ) {
      ErrorHandler.logError(
        error,
        stackTrace: stack,
        message: 'Failed to release waiting-room preview',
      );
    });
    try {
      await Future.wait([
        _release(),
        previewCleanup,
        if (cancel != null) cancel(),
      ]);
      return cancel != null;
    } catch (error, stack) {
      ErrorHandler.logError(
        error,
        stackTrace: stack,
        message: 'Failed to cancel admission',
      );
      return false;
    }
  }

  Future<void> _release() async {
    _admission?.dispose();
    _admission = null;
    _cancelRequest = null;
    final connection = _connection;
    _connection = null;
    try {
      await connection?.dispose();
    } catch (error, stack) {
      ErrorHandler.logError(
        error,
        stackTrace: stack,
        message: 'Failed to release waiting room',
      );
    }
  }
}
