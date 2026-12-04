import 'package:checks/checks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/media/media_error_classifier.dart';

void main() {
  group('classifyMediaError', () {
    test('distinguishes disposed media SDK object types', () {
      for (final (type, kind) in [
        ('MediaStreamTrack', MediaErrorKind.disposedMediaStreamTrack),
        ('RtpSender', MediaErrorKind.disposedRtpSender),
        ('RtpReceiver', MediaErrorKind.disposedRtpReceiver),
        ('RtpTransceiver', MediaErrorKind.disposedRtpTransceiver),
      ]) {
        check(
          classifyMediaError(
            PlatformException(code: 'media_error', message: '$type disposed'),
          ),
        ).equals(kind);
      }
    });

    test('recognizes missing visualizer implementation by actual channel', () {
      check(
        classifyMediaError(
          MissingPluginException(
            'No implementation found for method start on channel '
            'io.livekit.audio.visualizer',
          ),
        ),
      ).equals(MediaErrorKind.missingVisualizerChannel);
      check(
        classifyMediaError(
          MissingPluginException(
            'No implementation found for method listen on channel '
            'io.livekit.audio.visualizer/eventChannel-42',
          ),
        ),
      ).equals(MediaErrorKind.missingVisualizerChannel);
      check(
        classifyMediaError(
          PlatformException(
            code: 'unimplemented',
            message: 'No implementation on channel io.livekit.audio.visualizer',
          ),
        ),
      ).equals(MediaErrorKind.missingVisualizerChannel);
    });

    test(
      'leaves permission, hardware, network and unexpected errors unknown',
      () {
        for (final error in [
          PlatformException(code: 'permissionDenied', message: 'denied'),
          StateError('Camera is in use'),
          Exception('network connection failed'),
          StateError('unrelated failure'),
          MissingPluginException('No implementation on channel unrelated'),
          PlatformException(
            code: 'unimplemented',
            message: 'No implementation on channel unrelated',
          ),
        ]) {
          check(classifyMediaError(error)).isNull();
        }
      },
    );

    test(
      'requires a disposed marker and an unimplemented visualizer channel',
      () {
        check(
          classifyMediaError(StateError('MediaStreamTrack has been disposed')),
        ).isNull();
        check(classifyMediaError(Exception('RtpSender disposed'))).isNull();
        check(
          classifyMediaError(
            MissingPluginException('No implementation for visualizer.start'),
          ),
        ).isNull();
        check(
          classifyMediaError(
            PlatformException(
              code: 'channel-error',
              message:
                  'No implementation on channel io.livekit.audio.visualizer.extra',
            ),
          ),
        ).isNull();
      },
    );
  });
}
