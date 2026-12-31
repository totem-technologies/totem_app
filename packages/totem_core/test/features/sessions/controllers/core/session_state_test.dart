import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:livekit_client/livekit_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart'
    as state;

import 'package:totem_core/features/sessions/transport/session_transport.dart';

void main() {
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
      final cameraOff = options(camera: false);
      check(cameraOff == original).isFalse();
      check(
        sessionControllerProvider(cameraOff) ==
            sessionControllerProvider(original),
      ).isFalse();
      final microphoneOff = options(microphone: false);
      check(microphoneOff == original).isFalse();
      check(
        sessionControllerProvider(microphoneOff) ==
            sessionControllerProvider(original),
      ).isFalse();
      final speakerOff = options(speaker: false);
      check(speakerOff == original).isFalse();
      check(
        sessionControllerProvider(speakerOff) ==
            sessionControllerProvider(original),
      ).isFalse();
      final differentCamera = options(cameraId: 'different-camera');
      check(differentCamera == original).isFalse();
      check(
        sessionControllerProvider(differentCamera) ==
            sessionControllerProvider(original),
      ).isFalse();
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
    test('allows absent, ambiguous, and client-side network reasons', () {
      check(canOfflineStateOverrideDisconnectReason(null)).isTrue();
      check(
        canOfflineStateOverrideDisconnectReason(DisconnectReason.unknown),
      ).isTrue();
      check(
        canOfflineStateOverrideDisconnectReason(DisconnectReason.disconnected),
      ).isTrue();
      check(
        canOfflineStateOverrideDisconnectReason(
          DisconnectReason.reconnectAttemptsExceeded,
        ),
      ).isTrue();
    });

    test('preserves explicit server and user-initiated reasons', () {
      check(
        canOfflineStateOverrideDisconnectReason(
          DisconnectReason.clientInitiated,
        ),
      ).isFalse();
      check(
        canOfflineStateOverrideDisconnectReason(DisconnectReason.roomDeleted),
      ).isFalse();
      check(
        canOfflineStateOverrideDisconnectReason(
          DisconnectReason.serverShutdown,
        ),
      ).isFalse();
    });
  });

  group('session outcome vs technical disconnects', () {
    test('session outcomes stay distinct from technical disconnects', () {
      check(
        isSessionOutcomeDisconnectReason(DisconnectReason.clientInitiated),
      ).isTrue();
      check(
        isTechnicalDisconnectReason(DisconnectReason.clientInitiated),
      ).isFalse();
      check(
        isSessionOutcomeDisconnectReason(DisconnectReason.roomDeleted),
      ).isTrue();
      check(
        isTechnicalDisconnectReason(DisconnectReason.mediaFailure),
      ).isTrue();
      check(
        isSessionOutcomeDisconnectReason(DisconnectReason.mediaFailure),
      ).isFalse();
    });

    test('an unknown reason is neither', () {
      check(isSessionOutcomeDisconnectReason(null)).isFalse();
      check(isTechnicalDisconnectReason(null)).isFalse();
    });
  });

  group('classifySessionError', () {
    test('maps representative session failures to actionable categories', () {
      check(classifySessionError(null)).equals(SessionErrorCategory.unknown);
      check(
        classifySessionError(
          ConnectException('denied', reason: ConnectionErrorReason.NotAllowed),
        ),
      ).equals(SessionErrorCategory.accessDenied);
      check(
        classifySessionError(
          ConnectException('slow', reason: ConnectionErrorReason.Timeout),
        ),
      ).equals(SessionErrorCategory.serverUnreachable);
      check(
        classifySessionError(TrackCreateException()),
      ).equals(SessionErrorCategory.mediaDevice);
      check(
        classifySessionError(NegotiationError()),
      ).equals(SessionErrorCategory.connectionLost);
      check(
        classifySessionError(
          const RoomDisconnectionError(DisconnectReason.joinFailure),
        ),
      ).equals(SessionErrorCategory.serverUnreachable);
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

      check(
        classifySessionError(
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
        ),
      ).equals(SessionErrorCategory.serverUnreachable);
      check(
        classifySessionError(
          RoomTransportError(
            failure(
              SessionTransportFailureKind.connection,
              StateError('refused'),
              connectionFailure: SessionTransportConnectionFailure.notAllowed,
            ),
          ),
        ),
      ).equals(SessionErrorCategory.accessDenied);
      check(
        classifySessionError(
          failure(SessionTransportFailureKind.mediaConnection, StateError('x')),
        ),
      ).equals(SessionErrorCategory.serverUnreachable);
      check(
        classifySessionError(
          failure(SessionTransportFailureKind.publication, StateError('x')),
        ),
      ).equals(SessionErrorCategory.connectionLost);
      check(
        classifySessionError(
          failure(SessionTransportFailureKind.unexpected, StateError('x')),
        ),
      ).equals(SessionErrorCategory.unknown);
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
      check(
        classifySessionError(
          const RoomDisconnectionError(
            DisconnectReason.reconnectAttemptsExceeded,
          ),
          isOffline: true,
        ),
      ).equals(SessionErrorCategory.offline);
      check(
        classifySessionError(
          const RoomDisconnectionError(DisconnectReason.joinFailure),
          isOffline: true,
        ),
      ).equals(SessionErrorCategory.offline);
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
