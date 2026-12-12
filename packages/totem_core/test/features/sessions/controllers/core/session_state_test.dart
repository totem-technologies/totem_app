import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:livekit_client/livekit_client.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart'
    as state;

import 'package:totem_core/features/sessions/media/local_media.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

void main() {
  group('resolveDisconnectedReason', () {
    state.SessionRoomState sessionState({
      RoomStatus status = RoomStatus.ended,
      EndReason? endReason,
      bool removed = false,
      RemoveReason? removeReason,
    }) => state.SessionRoomState(
      connection: const state.ConnectionState(
        phase: state.SessionPhase.ended,
        state: state.RoomConnectionState.disconnected,
      ),
      participants: state.ParticipantsState(
        participants: const [],
        removed: removed,
        removeReason: removeReason,
      ),
      turn: state.SessionTurnState(
        roomState: RoomState(
          keeper: 'keeper',
          nextSpeaker: const Omittable(''),
          currentSpeaker: const Omittable(''),
          status: status,
          turnState: TurnState.idle,
          sessionSlug: 'session',
          statusDetail: status == RoomStatus.ended
              ? RoomStateStatusDetailEnded(
                  EndedDetail(reason: endReason ?? EndReason.keeperEnded),
                )
              : const RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: const [],
          version: 1,
          roundNumber: 1,
        ),
      ),
    );

    test('moderation removal takes precedence over duplicate identity', () {
      for (final (removeReason, expected) in [
        (RemoveReason.remove, SessionDisconnectedReason.removed),
        (RemoveReason.ban, SessionDisconnectedReason.banned),
      ]) {
        check(
          resolveDisconnectedReason(
            disconnectReason: DisconnectReason.duplicateIdentity,
            sessionState: sessionState(
              status: RoomStatus.active,
              removed: true,
              removeReason: removeReason,
            ),
          ),
        ).equals(expected);
      }
    });

    test('ended session state takes precedence over duplicate identity', () {
      check(
        resolveDisconnectedReason(
          disconnectReason: DisconnectReason.duplicateIdentity,
          sessionState: sessionState(endReason: EndReason.keeperAbsent),
        ),
      ).equals(SessionDisconnectedReason.keeperAbsent);
    });

    test('maps transport reasons and participant removal explicitly', () {
      final cases = <(DisconnectReason, SessionDisconnectedReason)>[
        (DisconnectReason.unknown, SessionDisconnectedReason.other),
        (
          DisconnectReason.signalingConnectionFailure,
          SessionDisconnectedReason.other,
        ),
        (
          DisconnectReason.participantRemoved,
          SessionDisconnectedReason.removed,
        ),
      ];
      for (final (disconnectReason, expected) in cases) {
        check(
          resolveDisconnectedReason(disconnectReason: disconnectReason),
        ).equals(expected);
      }
    });

    test(
      'session end overrides transport reasons and defaults to keeper ended',
      () {
        check(
          resolveDisconnectedReason(
            disconnectReason: DisconnectReason.signalingConnectionFailure,
            sessionEnded: true,
          ),
        ).equals(SessionDisconnectedReason.keeperEnded);
        check(
          resolveDisconnectedReason(),
        ).equals(SessionDisconnectedReason.keeperEnded);
      },
    );

    test('explicit reason is preserved unless a moved session has ended', () {
      check(
        resolveDisconnectedReason(
          disconnectReason: DisconnectReason.unknown,
          explicitReason: SessionDisconnectedReason.movedToAnotherDevice,
        ),
      ).equals(SessionDisconnectedReason.movedToAnotherDevice);
      check(
        resolveDisconnectedReason(
          explicitReason: SessionDisconnectedReason.movedToAnotherDevice,
          sessionEnded: true,
        ),
      ).equals(SessionDisconnectedReason.keeperEnded);
      check(
        resolveDisconnectedReason(
          explicitReason: SessionDisconnectedReason.banned,
          sessionEnded: true,
        ),
      ).equals(SessionDisconnectedReason.banned);
    });
  });

  test(
    'provider configuration identity includes changed media preferences',
    () {
      state.SessionOptions options({
        bool camera = true,
        bool microphone = true,
        bool speaker = true,
        String? cameraId,
      }) => state.SessionOptions(
        sessionSlug: 'same-slug',
        token: 'same-token',
        cameraEnabled: camera,
        microphoneEnabled: microphone,
        speakerEnabled: speaker,
        cameraOptions: cameraId == null
            ? const CameraCaptureOptions()
            : CameraCaptureOptions(deviceId: cameraId),
      );
      final original = options();
      check(original).equals(options());
      check(
        sessionControllerProvider(original),
      ).equals(sessionControllerProvider(options()));
      for (final changed in [
        options(camera: false),
        options(microphone: false),
        options(speaker: false),
        options(cameraId: 'different-camera'),
      ]) {
        check(changed == original).isFalse();
        check(
          sessionControllerProvider(changed) ==
              sessionControllerProvider(original),
        ).isFalse();
      }
    },
  );

  group('isInternetDisconnectReason', () {
    test('recognizes explicit client-side network failures', () {
      check(
        isInternetDisconnectReason(DisconnectReason.signalingConnectionFailure),
      ).equals(true);
      check(
        isInternetDisconnectReason(DisconnectReason.reconnectAttemptsExceeded),
      ).equals(true);
    });

    test('does not infer internet loss from a closed signaling connection', () {
      check(
        isInternetDisconnectReason(DisconnectReason.disconnected),
      ).equals(false);
    });
  });

  group('canOfflineStateOverrideDisconnectReason', () {
    test('allows ambiguous client-side reasons', () {
      for (final reason in <DisconnectReason?>[
        null,
        DisconnectReason.unknown,
        DisconnectReason.joinFailure,
        DisconnectReason.disconnected,
        DisconnectReason.signalingConnectionFailure,
        DisconnectReason.reconnectAttemptsExceeded,
        DisconnectReason.signalClose,
        DisconnectReason.mediaFailure,
      ]) {
        check(
          because: '$reason should allow a confirmed offline override',
          canOfflineStateOverrideDisconnectReason(reason),
        ).equals(true);
      }
    });

    test('preserves explicit server-side and user-initiated reasons', () {
      for (final reason in [
        DisconnectReason.clientInitiated,
        DisconnectReason.duplicateIdentity,
        DisconnectReason.serverShutdown,
        DisconnectReason.participantRemoved,
        DisconnectReason.roomDeleted,
        DisconnectReason.stateMismatch,
        DisconnectReason.migration,
        DisconnectReason.roomClosed,
        DisconnectReason.userUnavailable,
        DisconnectReason.userRejected,
        DisconnectReason.sipTrunkFailure,
        DisconnectReason.connectionTimeout,
        DisconnectReason.agentError,
      ]) {
        check(
          because: '$reason should keep its explicit disconnect messaging',
          canOfflineStateOverrideDisconnectReason(reason),
        ).equals(false);
      }
    });
  });

  group('session outcome vs technical disconnects', () {
    const outcomes = {
      DisconnectReason.clientInitiated,
      DisconnectReason.duplicateIdentity,
      DisconnectReason.participantRemoved,
      DisconnectReason.roomDeleted,
      DisconnectReason.roomClosed,
    };

    test('only real session outcomes keep the session-ended treatment', () {
      for (final reason in DisconnectReason.values) {
        check(
          because: '$reason',
          isSessionOutcomeDisconnectReason(reason),
        ).equals(outcomes.contains(reason));
        check(
          because: '$reason',
          isTechnicalDisconnectReason(reason),
        ).equals(!outcomes.contains(reason));
      }
    });

    test('an unknown reason is neither', () {
      check(isSessionOutcomeDisconnectReason(null)).isFalse();
      check(isTechnicalDisconnectReason(null)).isFalse();
    });
  });

  group('classifySessionError', () {
    test('maps LiveKit and session failures to what the user can do', () {
      final cases = <(Object?, SessionErrorCategory)>[
        (null, SessionErrorCategory.unknown),
        (StateError('boom'), SessionErrorCategory.unknown),
        (
          ConnectException('denied', reason: ConnectionErrorReason.NotAllowed),
          SessionErrorCategory.accessDenied,
        ),
        (
          ConnectException('slow', reason: ConnectionErrorReason.Timeout),
          SessionErrorCategory.serverUnreachable,
        ),
        (
          ConnectException('500', reason: ConnectionErrorReason.InternalError),
          SessionErrorCategory.serverUnreachable,
        ),
        (MediaConnectException(), SessionErrorCategory.serverUnreachable),
        (TrackCreateException(), SessionErrorCategory.mediaDevice),
        (
          Exception('getUserMedia(): DOMException, NotReadableError'),
          SessionErrorCategory.mediaDevice,
        ),
        (NegotiationError(), SessionErrorCategory.connectionLost),
        (
          MediaPublishException(TrackPublishException()),
          SessionErrorCategory.connectionLost,
        ),
        (
          RoomLiveKitError(MediaConnectException()),
          SessionErrorCategory.serverUnreachable,
        ),
        (
          const RoomDisconnectionError(DisconnectReason.mediaFailure),
          SessionErrorCategory.connectionLost,
        ),
        // LiveKit gives up the same way when only its server is unreachable,
        // so these only read as offline when connectivity agrees.
        (
          const RoomDisconnectionError(
            DisconnectReason.reconnectAttemptsExceeded,
          ),
          SessionErrorCategory.connectionLost,
        ),
        (
          const RoomDisconnectionError(
            DisconnectReason.signalingConnectionFailure,
          ),
          SessionErrorCategory.connectionLost,
        ),
        // A join that failed never connected, so nothing was lost.
        (
          const RoomDisconnectionError(DisconnectReason.joinFailure),
          SessionErrorCategory.serverUnreachable,
        ),
        // On web, LiveKit's validate request fails like this when its server
        // can't be reached.
        (
          ClientException('Failed to fetch'),
          SessionErrorCategory.serverUnreachable,
        ),
        (
          SessionJoinFailure(ClientException('Failed to fetch')),
          SessionErrorCategory.serverUnreachable,
        ),
        (
          SessionJoinFailure(TrackCreateException()),
          SessionErrorCategory.mediaDevice,
        ),
        (const SessionJoinFailure(), SessionErrorCategory.unknown),
      ];
      for (final (error, kind) in cases) {
        check(because: '$error', classifySessionError(error)).equals(kind);
      }
    });

    test('reads failures through the session transport boundary', () {
      SessionTransportFailure failure(
        SessionTransportFailureKind kind,
        Object cause, {
        SessionTransportConnectionFailure? connectionFailure,
      }) => SessionTransportFailure(
        kind,
        '$cause',
        cause: cause,
        stackTrace: StackTrace.empty,
        connectionFailure: connectionFailure,
      );

      final cases = <(Object, SessionErrorCategory)>[
        // Joins wrap the SDK error; the cause still decides.
        (
          SessionJoinFailure(
            failure(
              SessionTransportFailureKind.connection,
              ConnectException(
                'timed out',
                reason: ConnectionErrorReason.Timeout,
              ),
              connectionFailure: SessionTransportConnectionFailure.timeout,
            ),
          ),
          SessionErrorCategory.serverUnreachable,
        ),
        (
          RoomTransportError(
            failure(
              SessionTransportFailureKind.unexpected,
              ClientException('Failed to fetch'),
            ),
          ),
          SessionErrorCategory.serverUnreachable,
        ),
        // An unrecognised cause falls back to the transport's own reading.
        (
          RoomTransportError(
            failure(
              SessionTransportFailureKind.connection,
              StateError('refused'),
              connectionFailure: SessionTransportConnectionFailure.notAllowed,
            ),
          ),
          SessionErrorCategory.accessDenied,
        ),
        (
          failure(SessionTransportFailureKind.mediaConnection, StateError('x')),
          SessionErrorCategory.serverUnreachable,
        ),
        (
          failure(SessionTransportFailureKind.publication, StateError('x')),
          SessionErrorCategory.connectionLost,
        ),
        (
          failure(SessionTransportFailureKind.unexpected, StateError('x')),
          SessionErrorCategory.unknown,
        ),
      ];
      for (final (error, kind) in cases) {
        check(because: '$error', classifySessionError(error)).equals(kind);
      }
    });

    test('a confirmed offline device explains network failures', () {
      check(
        classifySessionError(MediaConnectException(), isOffline: true),
      ).equals(SessionErrorCategory.offline);
      check(
        classifySessionError(
          const RoomDisconnectionError(DisconnectReason.signalClose),
          isOffline: true,
        ),
      ).equals(SessionErrorCategory.offline);
      check(
        classifySessionError(null, isOffline: true),
      ).equals(SessionErrorCategory.offline);
      for (final reason in [
        DisconnectReason.reconnectAttemptsExceeded,
        DisconnectReason.signalingConnectionFailure,
        DisconnectReason.joinFailure,
      ]) {
        check(
          because: '$reason',
          classifySessionError(RoomDisconnectionError(reason), isOffline: true),
        ).equals(SessionErrorCategory.offline);
      }
    });

    test('being offline does not hide a device or access problem', () {
      check(
        classifySessionError(TrackCreateException(), isOffline: true),
      ).equals(SessionErrorCategory.mediaDevice);
      check(
        classifySessionError(
          ConnectException('denied', reason: ConnectionErrorReason.NotAllowed),
          isOffline: true,
        ),
      ).equals(SessionErrorCategory.accessDenied);
    });
  });
}
