import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';

import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/admission/declined_session_participants.dart';

import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/media/local_media.dart';
import 'package:totem_core/features/sessions/media/media_devices_provider.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/options/leave_session_confirmation_dialog.dart';
import 'package:totem_core/features/sessions/screens/options/more_options_popup.dart';

import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';

import 'package:totem_test_support/fake_auth_controller.dart';
import '../../../../setup.dart';
import '../../media/fake_local_media.dart';
import '../../media/test_participants.dart';
import '../../presentation/action_feedback_host.dart';
import '../../session_test_fixtures.dart';
import '../../session_test_mocks.dart';

class _ObservedRouter extends FakeTotemRouter {
  int exits = 0;
  @override
  void popOrHome([BuildContext? context]) {
    exits++;
  }
}

class _TestSessionDeviceController extends SessionDeviceController {
  _TestSessionDeviceController({
    this.deviceState = _defaultState,
    this.delegate,
  });

  static const _defaultState = SessionDeviceState(
    selectedCameraDeviceId: null,
    selectedAudioOutputDeviceId: null,
    isSpeakerphoneEnabled: false,
    isMicrophoneEnabled: false,
    isCameraEnabled: false,
  );

  final SessionDeviceState deviceState;
  final SessionDeviceController? delegate;

  @override
  SessionDeviceState build(SessionController session) => deviceState;

  @override
  Future<void> switchCameraPosition() =>
      delegate?.switchCameraPosition() ?? super.switchCameraPosition();

  @override
  Future<void> setSpeakerphone(bool enabled) =>
      delegate?.setSpeakerphone(enabled) ?? super.setSpeakerphone(enabled);

  @override
  Future<void> selectAudioOutputDevice(MediaDeviceInfo device) =>
      delegate?.selectAudioOutputDevice(device) ??
      super.selectAudioOutputDevice(device);

  @override
  Future<void> requestAudioOutputDevice() =>
      delegate?.requestAudioOutputDevice() ?? super.requestAudioOutputDevice();
}

SessionRoomState _sessionState({
  required RoomState roomState,
  List<ParticipantInfo> participants = const [],
}) {
  return SessionRoomState(
    connection: const ConnectionState(
      phase: SessionPhase.connected,
      state: RoomConnectionState.connected,
    ),
    participants: ParticipantsState(participants: participants),

    turn: SessionTurnState(roomState: roomState),
  );
}

SessionKeeperController? _activeKeeper;

final _sessionDetail = SessionDetailSchema(
  slug: 'test-session',
  title: 'Test session',
  space: MobileSpaceDetailSchema(
    slug: 'test-space',
    title: 'Test Space',
    imageLink: null,
    shortDescription: '',
    content: '',
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
    ),
    category: null,
    subscribers: 0,
    recurring: null,
    price: 0,
    nextEvents: const [],
  ),
  content: '',
  seatsLeft: 10,
  duration: 60,
  start: DateTime(2024),
  attending: true,
  open: true,
  started: true,
  cancelled: false,
  joinable: true,
  ended: false,
  rsvpUrl: '',
  joinUrl: null,
  subscribeUrl: '',
  calLink: '',
  subscribed: false,
  userTimezone: null,
  meetingProvider: MeetingProviderEnum.livekit,
);

Future<void> _pumpMoreOptions(
  WidgetTester tester, {
  required MockSessionController session,
  required SessionRoomState state,
  required _TestSessionDeviceController deviceController,
  List<MediaDeviceInfo> audioOutputs = const [],
  bool openAsPopup = false,
  bool isKeeper = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        currentSessionProvider.overrideWith((ref) => session),
        currentSessionStateProvider.overrideWithValue(state),
        isCurrentUserKeeperProvider.overrideWithValue(isKeeper),
        sessionAdmissionPreferencesProvider.overrideWith(
          (ref) async => FakeSessionAdmissionPreferences(),
        ),
        admittedSessionParticipantIdentitiesProvider.overrideWith(
          () => TestAdmittedSessionParticipantIdentities({
            state.roomState.keeper,
            ...state.participantsList.map(
              (participant) => participant.identity,
            ),
          }),
        ),
        sessionDeviceControllerProvider(
          session,
        ).overrideWith(() => deviceController),
        sessionKeeperControllerProvider(session).overrideWith(
          () => SessionKeeperControllerNotifierMock(_activeKeeper!),
        ),
        mediaDeviceCatalogProvider.overrideWithValue(
          FakeMediaDeviceCatalog(audioOutputs),
        ),
        userProfileProvider.overrideWith(
          (ref, slug) => Future.syncValue(
            PublicUserSchema(
              slug: Omittable(slug),
              name: Omittable('User $slug'),
              profileAvatarType: ProfileAvatarTypeEnum.td,
              circleCount: const Omittable(0),
              dateCreated: DateTime(2024),
            ),
          ),
        ),
      ],
      child: MaterialApp(
        home: ActionFeedbackHost(
          child: Scaffold(
            body: openAsPopup
                ? Builder(
                    builder: (context) => TextButton(
                      onPressed: () =>
                          showOptionsSheet(context, state, _sessionDetail),
                      child: const Text('Open options'),
                    ),
                  )
                : MoreOptions(session: _sessionDetail, isDialog: true),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  late MockSessionController session;
  late MockSessionDeviceController devices;
  late MockSessionKeeperController keeper;
  late _TestSessionDeviceController deviceController;

  setUpAll(() {
    setupAppConfig();
    registerFallbackValue(TrackSource.camera);
  });

  setUp(() {
    session = MockSessionController();
    devices = MockSessionDeviceController();
    keeper = MockSessionKeeperController();
    _activeKeeper = keeper;
    deviceController = _TestSessionDeviceController(delegate: devices);

    when(() => session.isCurrentUserKeeper()).thenReturn(true);
    when(() => devices.switchCameraPosition()).thenAnswer((_) async {});
    when(() => devices.requestAudioOutputDevice()).thenAnswer((_) async {});
    when(() => keeper.forcePassTotem()).thenAnswer((_) async {});
  });

  group('admission settings', () {
    testWidgets('is available to keepers', (tester) async {
      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable('user-2'),
          currentSpeaker: Omittable('user-1'),
          status: RoomStatus.active,
          turnState: TurnState.idle,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: ['user-1', 'user-2'],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );

      final admissionTile = find.ancestor(
        of: find.text('Require approval to join'),
        matching: find.byType(ListTile),
      );
      check(tester.widgetList(admissionTile)).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('opens declined participants for keepers', (tester) async {
      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable('user-2'),
          currentSpeaker: Omittable('user-1'),
          status: RoomStatus.active,
          turnState: TurnState.idle,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: ['user-1', 'user-2'],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MoreOptions)),
      );
      final provider = declinedSessionParticipantsProvider(
        'test-session',
        'keeper-1',
      );
      await container.read(provider.future);
      await container.read(provider.notifier).decline('user-1');
      await tester.pump();

      check(
        tester.widgetList(find.text('Declined Participants (1)')),
      ).length.equals(1);
      await tester.tap(find.text('Declined Participants (1)'));
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.text('Declined Participants')),
      ).length.equals(1);
      check(tester.widgetList(find.text('User user-1'))).length.equals(1);

      await tester.tap(
        find.byKey(const Key('close-declined-participants-modal')),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('are not available to non-keepers', (tester) async {
      when(() => session.isCurrentUserKeeper()).thenReturn(false);
      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable('user-2'),
          currentSpeaker: Omittable('user-1'),
          status: RoomStatus.active,
          turnState: TurnState.idle,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: ['user-1', 'user-2'],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
        isKeeper: false,
      );

      check(tester.widgetList(find.text('Require approval to join'))).isEmpty();
      check(tester.widgetList(find.text('Declined Participants'))).isEmpty();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump();
    });
  });

  group('session confirmation dialogs', () {
    final state = _sessionState(
      roomState: const RoomState(
        keeper: 'keeper-1',
        nextSpeaker: Omittable('user-2'),
        currentSpeaker: Omittable('user-1'),
        status: RoomStatus.active,
        turnState: TurnState.idle,
        sessionSlug: 'test-session',
        statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
        talkingOrder: ['user-1', 'user-2'],
        version: 1,
        roundNumber: 1,
      ),
    );

    testWidgets('leave action awaits session cleanup before navigating away', (
      tester,
    ) async {
      final router = _ObservedRouter();
      TotemRouter.instance = router;
      final cleanup = Completer<void>();
      final started = Completer<void>();
      when(() => session.leave()).thenAnswer((_) {
        started.complete();
        return cleanup.future;
      });
      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );
      await tester.tap(find.text('End session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave session').last);
      await tester.pumpAndSettle();
      check(started.isCompleted).isTrue();
      check(router.exits).equals(0);
      cleanup.complete();
      await tester.pump();
      check(router.exits).equals(1);
      verify(() => session.leave()).called(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('ending through the leave tile disconnects before navigating', (
      tester,
    ) async {
      final router = _ObservedRouter();
      TotemRouter.instance = router;
      when(() => keeper.endSession()).thenAnswer((_) async => true);
      when(() => session.leave()).thenAnswer((_) async {});
      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );

      await tester.tap(find.text('End session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End session for everyone'));
      await tester.pumpAndSettle();

      verify(() => keeper.endSession()).called(1);
      verify(() => session.leave()).called(1);
      check(router.exits).equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    for (final (label, expectedResult, endsSession) in [
      ('Cancel', null, false),
      ('Leave session', SessionExitAction.leave, false),
      ('End session for everyone', SessionExitAction.end, true),
    ]) {
      testWidgets('leave dialog: $label', (tester) async {
        TotemRouter.instance = FakeTotemRouter();
        when(() => keeper.endSession()).thenAnswer((_) async => true);
        await _pumpMoreOptions(
          tester,
          session: session,
          state: state,
          deviceController: deviceController,
        );

        final result = MoreOptions.showLeaveDialog(
          tester.element(find.byType(MoreOptions)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();

        check(await result).equals(expectedResult);
        check(tester.widgetList(find.byType(ConfirmationDialog))).isEmpty();
        if (endsSession) {
          verify(() => keeper.endSession()).called(1);
        } else {
          verifyNever(() => keeper.endSession());
        }
        verifyNever(() => session.leave());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('_onForcePass', () {
    // ── Preconditions ──────────────────────────────────────────────

    testWidgets('force pass tile is present but not tappable when idle', (
      tester,
    ) async {
      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable('user-2'),
          currentSpeaker: Omittable('user-1'),
          status: RoomStatus.active,
          turnState: TurnState.idle,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: ['user-1', 'user-2'],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );

      // Tile is rendered but with null onTap
      check(
        tester.widgetList(find.textContaining('Force pass')),
      ).length.equals(1);

      // Tapping does nothing — no dialog appears
      await tester.tap(find.textContaining('Force pass'));
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.byType(ConfirmationDialog)),
      ).length.equals(0);
    });

    testWidgets('force pass tile is not shown when not keeper', (tester) async {
      when(() => session.isCurrentUserKeeper()).thenReturn(false);

      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable('user-2'),
          currentSpeaker: Omittable('user-1'),
          status: RoomStatus.active,
          turnState: TurnState.speaking,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: ['user-1', 'user-2'],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
        isKeeper: false,
      );

      check(
        tester.widgetList(find.textContaining('Force pass')),
      ).length.equals(0);
    });

    testWidgets('force pass tile is not shown when not active', (tester) async {
      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable('user-2'),
          currentSpeaker: Omittable('user-1'),
          status: RoomStatus.waitingRoom,
          turnState: TurnState.speaking,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
          talkingOrder: ['user-1', 'user-2'],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );

      check(
        tester.widgetList(find.textContaining('Force pass')),
      ).length.equals(0);
    });

    // ── Dialog content: normal speaking turn ───────────────────────

    testWidgets(
      'shows confirmation dialog with next participant name from list',
      (tester) async {
        final p1 = testParticipant('user-1', name: 'p1');
        final p2 = testParticipant('user-2', name: 'p2');

        final state = _sessionState(
          roomState: const RoomState(
            keeper: 'keeper-1',
            nextSpeaker: Omittable('user-2'),
            currentSpeaker: Omittable('user-1'),
            status: RoomStatus.active,
            turnState: TurnState.speaking,
            sessionSlug: 'test-session',
            statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
            talkingOrder: ['user-1', 'user-2', 'user-3'],
            version: 1,
            roundNumber: 1,
          ),
          participants: [p1, p2],
        );

        await _pumpMoreOptions(
          tester,
          session: session,
          state: state,
          deviceController: deviceController,
        );

        await tester.tap(find.textContaining('Force pass'));
        await tester.pumpAndSettle();

        // p2 is in participants list — uses MockLocalParticipant name
        check(tester.widgetList(find.textContaining(p2.name))).length.equals(1);
        check(
          tester.widgetList(find.textContaining("the current speaker's turn")),
        ).length.equals(1);
        check(tester.widgetList(find.text('Are you sure?'))).length.equals(1);
      },
    );

    // ── Confirm action: success ────────────────────────────────────

    testWidgets(
      'a failed force pass keeps the dialog open with a banner, and confirming again passes',
      (tester) async {
        final state = _sessionState(
          roomState: const RoomState(
            keeper: 'keeper-1',
            nextSpeaker: Omittable('user-2'),
            currentSpeaker: Omittable('user-1'),
            status: RoomStatus.active,
            turnState: TurnState.speaking,
            sessionSlug: 'test-session',
            statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
            talkingOrder: ['user-1', 'user-2'],
            version: 1,
            roundNumber: 1,
          ),
          participants: [
            testParticipant('user-1', name: 'p1'),
            testParticipant('user-2', name: 'p2'),
          ],
        );
        var attempts = 0;
        when(() => keeper.forcePassTotem()).thenAnswer((_) async {
          attempts++;
          if (attempts == 1) throw AppNetworkException.noConnection();
        });

        await _pumpMoreOptions(
          tester,
          session: session,
          state: state,
          deviceController: deviceController,
          openAsPopup: true,
        );
        await tester.tap(find.text('Open options'));
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('Force pass'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Force pass'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        check(find.text("Couldn't pass to p2").evaluate()).isNotEmpty();
        check(
          find.text("The totem hasn't moved. Please try again.").evaluate(),
        ).isNotEmpty();
        check(
          tester.widgetList(find.byType(ConfirmationDialog)),
        ).length.equals(1);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Force pass'));
        await tester.pumpAndSettle();
        check(attempts).equals(2);
        check(tester.widgetList(find.byType(ConfirmationDialog))).isEmpty();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
      // auto_size_text's notification banner does not dispose its TextPainters.
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );

    // ── Early return ───────────────────────────────────────────────

    testWidgets('returns early when nextParticipantIdentity is null', (
      tester,
    ) async {
      // empty talkingOrder → nextParticipantIdentity returns null
      final state = _sessionState(
        roomState: const RoomState(
          keeper: 'keeper-1',
          nextSpeaker: Omittable(null),
          currentSpeaker: Omittable(null),
          status: RoomStatus.active,
          turnState: TurnState.speaking,
          sessionSlug: 'test-session',
          statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: [],
          version: 1,
          roundNumber: 1,
        ),
      );

      await _pumpMoreOptions(
        tester,
        session: session,
        state: state,
        deviceController: deviceController,
      );

      // The tile is still shown (turnState != idle) so tap it
      await tester.tap(find.textContaining('Force pass'));
      await tester.pumpAndSettle();

      // No dialog should appear because nextParticipantIdentity is null
      check(
        tester.widgetList(find.byType(ConfirmationDialog)),
      ).length.equals(0);
      verifyNever(() => keeper.forcePassTotem());
    });
  });

  group('mute everyone', () {
    testWidgets(
      'a failure after the options popup closes still shows a room banner',
      (tester) async {
        final pendingMute = Completer<void>();
        when(() => keeper.muteEveryone()).thenAnswer((_) => pendingMute.future);
        await _pumpMoreOptions(
          tester,
          session: session,
          state: _sessionState(
            roomState: const RoomState(
              keeper: 'keeper-1',
              nextSpeaker: Omittable('user-2'),
              currentSpeaker: Omittable('user-1'),
              status: RoomStatus.active,
              turnState: TurnState.speaking,
              sessionSlug: 'test-session',
              statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
              talkingOrder: ['user-1', 'user-2'],
              version: 1,
              roundNumber: 1,
            ),
          ),
          deviceController: deviceController,
          openAsPopup: true,
        );
        await tester.tap(find.text('Open options'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Mute everyone'));
        await tester.pumpAndSettle();
        check(find.byType(MoreOptions).evaluate()).isEmpty();
        verify(() => keeper.muteEveryone()).called(1);

        pendingMute.completeError(AppNetworkException.noConnection());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        check(find.text("Couldn't mute everyone").evaluate()).isNotEmpty();
        check(
          find.text('Please check your connection and try again.').evaluate(),
        ).isNotEmpty();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
      // auto_size_text's notification banner does not dispose its TextPainters.
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );
  });

  group('audio output', () {
    const roomState = RoomState(
      keeper: 'keeper-1',
      nextSpeaker: Omittable('user-2'),
      currentSpeaker: Omittable('user-1'),
      status: RoomStatus.active,
      turnState: TurnState.speaking,
      sessionSlug: 'test-session',
      statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
      talkingOrder: ['user-1'],
      version: 1,
      roundNumber: 1,
    );

    SessionDeviceState deviceState({
      required bool supportsSelection,
      required bool supportsChooser,
      String? selectedAudioOutputDeviceId,
    }) => SessionDeviceState(
      selectedCameraDeviceId: null,
      selectedAudioOutputDeviceId: selectedAudioOutputDeviceId,
      isSpeakerphoneEnabled: false,
      isMicrophoneEnabled: false,
      isCameraEnabled: false,
      supportsAudioOutputSelection: supportsSelection,
      supportsAudioOutputChooser: supportsChooser,
    );

    testWidgets('shows output choices for any browser with multiple outputs', (
      tester,
    ) async {
      await _pumpMoreOptions(
        tester,
        session: session,
        state: _sessionState(roomState: roomState),
        deviceController: _TestSessionDeviceController(
          deviceState: deviceState(
            supportsSelection: true,
            supportsChooser: false,
          ),
        ),
        audioOutputs: [
          fakeAudioOutput('default', 'Default'),
          fakeAudioOutput('earpiece', 'Earpiece'),
        ],
      );
      await tester.pump();

      check(
        tester.widgetList(find.byType(DropdownButton<MediaDeviceInfo>)),
      ).isNotEmpty();
    });

    testWidgets('uses distinct labels for unnamed selectable outputs', (
      tester,
    ) async {
      await _pumpMoreOptions(
        tester,
        session: session,
        state: _sessionState(roomState: roomState),
        deviceController: _TestSessionDeviceController(
          deviceState: deviceState(
            supportsSelection: true,
            supportsChooser: false,
            selectedAudioOutputDeviceId: 'headphones',
          ),
        ),
        audioOutputs: [
          fakeAudioOutput('default', ''),
          fakeAudioOutput('headphones', ''),
        ],
      );
      await tester.pump();

      check(tester.widgetList(find.text('Speaker 2'))).isNotEmpty();
    });

    testWidgets('shows the browser chooser when only default is visible', (
      tester,
    ) async {
      await _pumpMoreOptions(
        tester,
        session: session,
        state: _sessionState(roomState: roomState),
        deviceController: _TestSessionDeviceController(
          deviceState: deviceState(
            supportsSelection: true,
            supportsChooser: true,
          ),
          delegate: devices,
        ),
        audioOutputs: [fakeAudioOutput('default', 'Default')],
      );
      await tester.pump();

      check(
        tester.widgetList(find.text('Allow or choose audio output')),
      ).length.equals(1);
      await tester.tap(find.text('Allow or choose audio output'));
      verify(() => devices.requestAudioOutputDevice()).called(1);
    });

    testWidgets('uses system-controlled output without a chooser', (
      tester,
    ) async {
      await _pumpMoreOptions(
        tester,
        session: session,
        state: _sessionState(roomState: roomState),
        deviceController: _TestSessionDeviceController(
          deviceState: deviceState(
            supportsSelection: true,
            supportsChooser: false,
          ),
        ),
        audioOutputs: [fakeAudioOutput('default', 'Default')],
      );
      await tester.pump();

      check(
        tester.widgetList(
          find.text('Audio output — Controlled by your device'),
        ),
      ).length.equals(1);
    });

    testWidgets('does not expose choices when setSinkId is unsupported', (
      tester,
    ) async {
      await _pumpMoreOptions(
        tester,
        session: session,
        state: _sessionState(roomState: roomState),
        deviceController: _TestSessionDeviceController(
          deviceState: deviceState(
            supportsSelection: false,
            supportsChooser: true,
          ),
        ),
        audioOutputs: [
          fakeAudioOutput('default', 'Default'),
          fakeAudioOutput('headphones', 'Headphones'),
        ],
      );
      await tester.pump();

      check(
        tester.widgetList(
          find.text('Audio output — Controlled by your device'),
        ),
      ).length.equals(1);
      check(
        tester.widgetList(find.text('Allow or choose audio output')),
      ).isEmpty();
    });
  });
}
