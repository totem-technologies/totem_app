import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:checks/checks.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

void main() {
  group('SessionController video codecs by platform', () {
    test('native selects h265 with h264 backup', () {
      final options = SessionController.videoPublishOptionsForPlatform(
        isWeb: false,
        isWasm: false,
      );
      check(options.videoCodec).equals('h265');
      check(options.backupVideoCodec.enabled).isTrue();
      check(options.backupVideoCodec.codec).equals('h264');
    });

    test('JavaScript web selects h264 with h264 backup', () {
      final options = SessionController.videoPublishOptionsForPlatform(
        isWeb: true,
        isWasm: false,
      );
      check(options.videoCodec).equals('h264');
      check(options.backupVideoCodec.enabled).isTrue();
      check(options.backupVideoCodec.codec).equals('h264');
    });

    test('Wasm web selects h264 with h264 backup', () {
      final options = SessionController.videoPublishOptionsForPlatform(
        isWeb: true,
        isWasm: true,
      );
      check(options.videoCodec).equals('h264');
      check(options.backupVideoCodec.enabled).isTrue();
      check(options.backupVideoCodec.codec).equals('h264');
    });

    test('Wasm selects h264 with h264 backup', () {
      final options = SessionController.videoPublishOptionsForPlatform(
        isWeb: false,
        isWasm: true,
      );
      check(options.videoCodec).equals('h264');
      check(options.backupVideoCodec.enabled).isTrue();
      check(options.backupVideoCodec.codec).equals('h264');
    });
  });

  group('SessionController defaultVideoPublishOptions', () {
    test('uses the codec for the current runtime', () {
      check(
        SessionController.defaultVideoPublishOptions.videoCodec,
      ).equals(kIsWeb || kIsWasm ? 'h264' : 'h265');
    });

    test('configures h264 as backup video codec', () {
      final backup =
          SessionController.defaultVideoPublishOptions.backupVideoCodec;
      check(backup.enabled).equals(true);
      check(backup.codec).equals('h264');
    });
  });
}
