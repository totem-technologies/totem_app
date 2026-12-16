import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart'
    hide ConnectionState, logger;
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_preview_card.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

import 'package:totem_test_support/fake_auth_controller.dart';
import '../livekit_mocks.dart';

void main() {
  late VoidCallback restoreWebRtcChannels;

  setUpAll(() {
    restoreWebRtcChannels = stubFlutterWebRtcChannels();
  });

  tearDownAll(() {
    restoreWebRtcChannels();
  });

  Future<void> pumpPreview(WidgetTester tester, Widget child) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.unauthenticated()),
          ),
        ],
        child: MaterialApp(home: Scaffold(body: child)),
      ),
    );
  }

  group('LocalParticipantCard', () {
    testWidgets('keeps a local renderer mounted while the camera is covered', (
      tester,
    ) async {
      final cameraOn = ValueNotifier(true);
      final track = MockLocalVideoTrack();
      when(() => track.sid).thenReturn('local-track');
      addTearDown(cameraOn.dispose);

      await pumpPreview(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: cameraOn,
          builder: (_, isCameraOn, _) =>
              LocalParticipantCard(isCameraOn: isCameraOn, videoTrack: track),
        ),
      );
      await tester.pumpAndSettle();
      final renderer = tester.element(find.byType(VideoTrackRenderer));

      void checkAvatarLayer({required bool coversVideo}) {
        final stack = tester.widget<Stack>(
          find
              .descendant(
                of: find.byType(LocalParticipantCardView),
                matching: find.byType(Stack),
              )
              .first,
        );
        final videoIndex = stack.children.indexWhere(
          (child) => child.key == const ValueKey('prejoin-video-renderer'),
        );
        final avatarIndex = stack.children.indexWhere(
          (child) =>
              child is Positioned &&
              child.child is IgnorePointer &&
              (child.child as IgnorePointer).child is UserAvatar,
        );
        check(videoIndex).isGreaterThan(-1);
        check(avatarIndex).isGreaterThan(-1);
        check(avatarIndex > videoIndex).equals(coversVideo);
      }

      checkAvatarLayer(coversVideo: false);
      cameraOn.value = false;
      await tester.pump();

      check(
        tester.element(find.byType(VideoTrackRenderer)),
      ).identicalTo(renderer);
      checkAvatarLayer(coversVideo: true);

      cameraOn.value = true;
      await tester.pump();

      check(
        tester.element(find.byType(VideoTrackRenderer)),
      ).identicalTo(renderer);
      checkAvatarLayer(coversVideo: false);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
