import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';

part 'session_repository.g.dart';

const _shortTimeoutDuration = Duration(seconds: 10);
const _timeoutDuration = Duration(seconds: 15);

/// Maximum POST attempts when the server asks us to refresh state due to a
/// [ErrorCode.staleVersion] race. Each attempt bumps the version, so retrying
/// makes progress.
const _maxStaleVersionAttempts = 3;

bool _isStaleVersionError(ErrorCode? code) => code == ErrorCode.staleVersion;

bool _isInvalidTransitionError(ErrorCode? code) =>
    code == ErrorCode.invalidTransition;

bool isTerminalSessionJoinError(Object? error) {
  final response = error is ApiError ? error.error : error;
  return switch (response) {
    RoomErrorResponse(:final code)
        when code == ErrorCode.notJoinable ||
            code == ErrorCode.roomAlreadyEnded ||
            code == ErrorCode.roomNotActive =>
      true,
    _ => false,
  };
}

Future<RoomState> _postEvent({
  required ClientApi apiService,
  required String sessionSlug,
  required EventRequestEvent event,
  required int lastSeenVersion,
  required String operationName,
  Duration? timeout,
}) async {
  // ── staleVersion: retry loop with version bumps ──────────────────────
  var version = lastSeenVersion;

  for (var attempt = 0; attempt < _maxStaleVersionAttempts; attempt++) {
    final isLastStateAttempt = attempt >= _maxStaleVersionAttempts - 1;
    try {
      return await RepositoryUtils.handleApiCall<RoomState>(
        apiCall: () => apiService.rooms.totemRoomsApiPostEvent(
          sessionSlug: sessionSlug,
          body: EventRequest(event: event, lastSeenVersion: version),
        ),
        operationName: operationName,
        timeout: timeout,
        diagnostics: {
          'session_slug': sessionSlug,
          'event': event.runtimeType.toString(),
          'last_seen_version': version,
          'state_attempt': attempt + 1,
          'total_state_attempts': _maxStaleVersionAttempts,
        },
        shouldReport: (error) {
          if (error is! ApiError<RoomState, RoomErrorResponse>) return true;
          final code = error.error?.code;
          if (_isInvalidTransitionError(code)) return false;
          if (_isStaleVersionError(code)) return isLastStateAttempt;
          return true;
        },
      );
    } on ApiError<RoomState, RoomErrorResponse> catch (error) {
      final code = error.error?.code;

      // ── invalidTransition: single refresh + single retry ────────────
      if (_isInvalidTransitionError(code)) {
        final roomState = await RepositoryUtils.handleApiCall<RoomState>(
          apiCall: () =>
              apiService.rooms.totemRoomsApiGetState(sessionSlug: sessionSlug),
          operationName: 'refresh room state',
          retryOnNetworkError: true,
          timeout: timeout,
          diagnostics: {'session_slug': sessionSlug},
        );

        return await RepositoryUtils.handleApiCall<RoomState>(
          apiCall: () => apiService.rooms.totemRoomsApiPostEvent(
            sessionSlug: sessionSlug,
            body: EventRequest(
              event: event,
              lastSeenVersion: roomState.version,
            ),
          ),
          operationName: operationName,
          timeout: timeout,
          diagnostics: {
            'session_slug': sessionSlug,
            'event': event.runtimeType.toString(),
            'last_seen_version': roomState.version,
          },
        );
      }

      // ── staleVersion: bump version and loop ─────────────────────────
      if (!_isStaleVersionError(code)) {
        rethrow;
      }

      if (isLastStateAttempt) {
        rethrow;
      }

      final roomState = await RepositoryUtils.handleApiCall<RoomState>(
        apiCall: () =>
            apiService.rooms.totemRoomsApiGetState(sessionSlug: sessionSlug),
        operationName: 'refresh room state',
        retryOnNetworkError: true,
        timeout: timeout,
        diagnostics: {'session_slug': sessionSlug},
      );
      version = roomState.version;
    }
  }

  throw StateError('_postEvent loop exhausted');
}

@riverpod
Future<RoomState> roomState(Ref ref, String sessionSlug) {
  final apiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<RoomState>(
    apiCall: () =>
        apiService.rooms.totemRoomsApiGetState(sessionSlug: sessionSlug),
    operationName: 'get room state',
    timeout: _shortTimeoutDuration,
    diagnostics: {'session_slug': sessionSlug},
    // The passive poll loop reports sustained outages after recovery fails.
    shouldReport: (_) => false,
  );
}

@riverpod
SessionRepository sessionRepository(Ref ref) => SessionRepository(ref);

/// Executes session mutations explicitly; reads remain in the providers above.
class SessionRepository {
  SessionRepository(this.ref);
  final Ref ref;

  ClientApi get _api => ref.read(apiServiceProvider);

  Future<JoinResponse> joinSession(String slug) =>
      RepositoryUtils.handleApiCall<JoinResponse>(
        apiCall: () => _api.rooms.totemRoomsApiJoinRoom(sessionSlug: slug),
        operationName: 'join session',
        timeout: _shortTimeoutDuration,
        diagnostics: {'session_slug': slug},
        shouldReport: (error) => !isTerminalSessionJoinError(error),
      );

  Future<RoomState> reconcileRoom(String slug) =>
      RepositoryUtils.handleApiCall<RoomState>(
        apiCall: () => _api.rooms.totemRoomsApiReconcileRoom(sessionSlug: slug),
        operationName: 'reconcile room state',
        timeout: _shortTimeoutDuration,
        diagnostics: {'session_slug': slug},
        shouldReport: (_) => false,
      );

  Future<void> removeParticipant(String slug, String identity) =>
      RepositoryUtils.handleApiCall<void>(
        apiCall: () => _api.rooms.totemRoomsApiRemove(
          sessionSlug: slug,
          participantIdentity: identity,
        ),
        operationName: 'remove participant',
      );

  Future<void> muteParticipant(String slug, String identity) =>
      RepositoryUtils.handleApiCall<void>(
        apiCall: () => _api.rooms.totemRoomsApiMute(
          sessionSlug: slug,
          participantIdentity: identity,
        ),
        operationName: 'mute participant',
      );

  Future<void> muteEveryone(String slug) =>
      RepositoryUtils.handleApiCall<void>(
        apiCall: () => _api.rooms.totemRoomsApiMuteAll(sessionSlug: slug),
        operationName: 'mute everyone',
      ).timeout(
        _shortTimeoutDuration,
        onTimeout: () => throw AppNetworkException.timeout(),
      );

  Future<void> disableParticipantCamera(String slug, String identity) =>
      RepositoryUtils.handleApiCall<void>(
        apiCall: () => _api.rooms.totemRoomsApiDisableCamera(
          sessionSlug: slug,
          participantIdentity: identity,
        ),
        operationName: 'disable camera',
      );

  Future<RoomState> passTotem(
    String slug,
    int version, {
    String? roundMessage,
    int? sessionPromptId,
  }) => _postEvent(
    apiService: _api,
    sessionSlug: slug,
    event: EventRequestEventPassStick(
      PassStickEvent(
        prompt: roundMessage == null
            ? const Omittable.absent()
            : Omittable(roundMessage),
        sessionPromptId: sessionPromptId == null
            ? const Omittable.absent()
            : Omittable(sessionPromptId),
      ),
    ),
    lastSeenVersion: version,
    operationName: 'pass totem',
    timeout: _timeoutDuration,
  );

  Future<RoomState> acceptTotem(String slug, int version) => _postEvent(
    apiService: _api,
    sessionSlug: slug,
    event: const EventRequestEventAcceptStick(AcceptStickEvent()),
    lastSeenVersion: version,
    operationName: 'accept totem',
    timeout: _timeoutDuration,
  );

  Future<RoomState> setSessionPrompt(
    String slug,
    int version, {
    String? customPrompt,
    int? sessionPromptId,
    bool clearPrompt = false,
  }) {
    assert(
      [
            customPrompt != null,
            sessionPromptId != null,
            clearPrompt,
          ].where((value) => value).length ==
          1,
      'Choose one prompt action.',
    );
    return _postEvent(
      apiService: _api,
      sessionSlug: slug,
      event: EventRequestEventSetPrompt(
        SetPromptEvent(
          prompt: customPrompt == null
              ? const Omittable.absent()
              : Omittable(customPrompt),
          sessionPromptId: sessionPromptId == null
              ? const Omittable.absent()
              : Omittable(sessionPromptId),
        ),
      ),
      lastSeenVersion: version,
      operationName: 'set session prompt',
    );
  }

  Future<RoomState> forcePassTotem(String slug, int version) => _postEvent(
    apiService: _api,
    sessionSlug: slug,
    event: const EventRequestEventForcePassStick(ForcePassStickEvent()),
    lastSeenVersion: version,
    operationName: 'force pass totem',
    timeout: _timeoutDuration,
  );

  Future<RoomState> reorderParticipants(
    String slug,
    List<String> order,
    int version,
  ) =>
      _postEvent(
        apiService: _api,
        sessionSlug: slug,
        event: EventRequestEventReorder(ReorderEvent(talkingOrder: order)),
        lastSeenVersion: version,
        operationName: 'reorder participants',
      ).timeout(
        _shortTimeoutDuration,
        onTimeout: () => throw AppNetworkException.timeout(),
      );

  Future<RoomState> startSession(String slug, int version, {String? prompt}) =>
      _postEvent(
        apiService: _api,
        sessionSlug: slug,
        event: EventRequestEventStartRoom(
          StartRoomEvent(
            prompt: prompt == null
                ? const Omittable.absent()
                : Omittable(prompt),
          ),
        ),
        lastSeenVersion: version,
        operationName: 'start session',
      );

  Future<RoomState> endSession(String slug, int version) => _postEvent(
    apiService: _api,
    sessionSlug: slug,
    event: const EventRequestEventEndRoom(
      EndRoomEvent(reason: EndReason.keeperEnded),
    ),
    lastSeenVersion: version,
    operationName: 'end session',
  );

  Future<RoomState> banParticipant(
    String slug,
    String participantSlug,
    int version,
  ) => _postEvent(
    apiService: _api,
    sessionSlug: slug,
    event: EventRequestEventBanParticipant(
      BanParticipantEvent(participantSlug: participantSlug),
    ),
    lastSeenVersion: version,
    operationName: 'ban participant',
  );

  Future<RoomState> unbanParticipant(
    String slug,
    String participantSlug,
    int version,
  ) => _postEvent(
    apiService: _api,
    sessionSlug: slug,
    event: EventRequestEventUnbanParticipant(
      UnbanParticipantEvent(participantSlug: participantSlug),
    ),
    lastSeenVersion: version,
    operationName: 'unban participant',
  );

  Future<void> sendFeedback(
    String slug,
    SessionFeedbackOptions feedback, [
    String? message,
  ]) => RepositoryUtils.handleApiCall<void>(
    apiCall: () => _api.spaces.totemSpacesMobileApiPostSessionFeedback(
      eventSlug: slug,
      body: SessionFeedbackSchema(
        feedback: feedback,
        message: message == null
            ? const Omittable.absent()
            : Omittable(message),
      ),
    ),
    operationName: 'send session feedback',
  );
}
