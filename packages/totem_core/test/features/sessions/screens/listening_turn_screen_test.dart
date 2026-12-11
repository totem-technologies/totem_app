// ignore_for_file: comment_references

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/permissions/adapters/media_permission_adapter.dart';
import 'package:totem_core/features/permissions/media_control.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/permissions/platform_info.dart';
import 'package:totem_core/features/permissions/ui/recovery.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/listening_turn_screen.dart';
import 'package:totem_core/features/sessions/screens/speaking_turn_screen.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';
import 'package:totem_core/features/sessions/widgets/action_button.dart';
import 'package:totem_core/features/sessions/widgets/emoji_bar.dart';
import 'package:totem_core/features/sessions/widgets/grounding_marquee.dart';
import 'package:totem_core/features/sessions/widgets/participant_card.dart';
import 'package:totem_core/features/sessions/widgets/session_keyboard_shortcuts.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../../permissions/fake_media_permission_adapter.dart';
import '../controllers/core/session_controller_mock.dart';
import '../controllers/features/session_device_controller_mock.dart';
import '../livekit_mocks.dart';
import '../media/test_participants.dart';
import '../media/test_room_transport.dart';
import '../session_test_fixtures.dart';
import '../session_test_mocks.dart';

/// A minimal [SessionDetailSchema] for testing.
SessionDetailSchema _createTestSession() {
  return SessionDetailSchema(
    slug: 'test-session',
    title: 'Test session',
    space: MobileSpaceDetailSchema(
      slug: 'test-space',
      title: 'Test Space',
      imageLink: null,
      shortDescription: 'A test space.',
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
    start: DateTime(2024, 6, 1),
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
}

/// Creates a [MockRemoteParticipant] with [createListener] stubbed.
ParticipantInfo _mockRemote(String id, String name) =>
    testParticipant(id, name: name);

List<ParticipantInfo> _buildParticipantsWithLocal(
  MockLocalParticipant localParticipant,
  int count,
) {
  final local = testParticipant(
    localParticipant.identity,
    name: localParticipant.name,
    isLocal: true,
  );
  if (count <= 1) return [local];

  return [
    local,
    ...List.generate(
      count - 1,
      (index) => _mockRemote('user-${index + 2}', 'User ${index + 2}'),
    ),
  ];
}

SessionRoomState _buildState({
  RoomStatus status = RoomStatus.active,
  TurnState turnState = TurnState.idle,
  String keeper = 'keeper-1',
  String currentSpeaker = 'speaker-1',
  String? nextSpeaker = 'user-2',
  List<String> talkingOrder = const [],
  List<ParticipantInfo>? participants,
}) {
  final defaultParticipants =
      participants ??
      [
        _mockRemote('user-1', 'User One'),
        _mockRemote('user-2', 'User Two'),
        _mockRemote('speaker-1', 'Speaker One'),
        _mockRemote('keeper-1', 'The Keeper'),
      ];

  return SessionRoomState(
    connection: const ConnectionState(
      phase: SessionPhase.connected,
      state: RoomConnectionState.connected,
    ),
    participants: ParticipantsState(participants: defaultParticipants),

    turn: SessionTurnState(
      roomState: RoomState(
        keeper: keeper,
        nextSpeaker: Omittable(nextSpeaker ?? ''),
        currentSpeaker: Omittable(currentSpeaker),
        status: status,
        turnState: turnState,
        sessionSlug: 'test-session',
        statusDetail: status == RoomStatus.waitingRoom
            ? const RoomStateStatusDetailWaitingRoom(WaitingRoomDetail())
            : const RoomStateStatusDetailActive(ActiveDetail()),
        talkingOrder: talkingOrder,
        version: 1,
        roundNumber: 1,
      ),
    ),
  );
}

List<String> _participantGridIdentities(WidgetTester tester) {
  return tester
      .widgetList<ParticipantCard>(find.byType(ParticipantCard))
      .map((card) => card.participant.identity)
      .toList();
}

class _MutableSessionState extends Notifier<SessionRoomState> {
  _MutableSessionState(this.initial);

  final SessionRoomState initial;

  @override
  SessionRoomState build() => initial;

  SessionRoomState get value => state;
  set value(SessionRoomState value) => state = value;
}

void main() {
  late MockSessionController session;
  late MockSessionDeviceController devices;
  late MockSessionMessagingController messaging;
  late MockLocalParticipant localParticipant;
  late FakeRoom room;

  setUpAll(() {
    registerFallbackValue(TrackSource.camera);
  });

  setUp(() {
    session = MockSessionController();
    devices = MockSessionDeviceController();
    messaging = MockSessionMessagingController();
    localParticipant = MockLocalParticipant('user-1');
    room = FakeRoom(localParticipant);

    when(() => session.room).thenReturn(room);
    final transport = TestRoomTransport(room);
    addTearDown(transport.dispose);
    when(() => session.transport).thenReturn(transport);
    when(() => session.devices).thenReturn(devices);
    when(() => session.options).thenReturn(testSessionOptions);
    when(() => session.messaging).thenReturn(messaging);
    when(() => session.isCurrentUserKeeper()).thenReturn(false);
    when(() => devices.isCameraEnabled).thenReturn(false);
    when(() => devices.isMicrophoneEnabled).thenReturn(false);
    when(() => devices.isSpeakerphoneEnabled).thenReturn(false);
    when(() => devices.selectedCameraDeviceId).thenReturn(null);
    when(() => devices.selectedAudioOutputDeviceId).thenReturn(null);
    when(
      () => devices.turnOn(MediaKind.microphone),
    ).thenAnswer((_) async => const TurnedOn());
    when(() => devices.disableMicrophone()).thenAnswer((_) async {});
    when(
      () => devices.turnOn(MediaKind.camera),
    ).thenAnswer((_) async => const TurnedOn());
    when(() => devices.disableCamera()).thenAnswer((_) async {});
    when(() => messaging.sendReaction(any())).thenAnswer((_) async {});

    when(
      () =>
          localParticipant.getTrackPublicationBySource(TrackSource.microphone),
    ).thenReturn(null);
    when(
      () => localParticipant.getTrackPublicationBySource(TrackSource.camera),
    ).thenReturn(null);
    when(() => localParticipant.isCameraEnabled()).thenReturn(false);
  });

  Future<void> pumpListeningTurn(
    WidgetTester tester, {
    required SessionRoomState sessionState,
    String currentUserSlug = 'user-1',
    bool isKeeper = false,
    Set<String>? admittedIdentities,
    Size viewportSize = const Size(390, 844),
    RoomScreen currentScreen = RoomScreen.listening,
    FakeMediaPermissionAdapter? adapter,
    NotifierProvider<_MutableSessionState, SessionRoomState>? mutableState,
  }) async {
    when(() => session.state).thenReturn(sessionState);
    tester.view
      ..physicalSize = viewportSize
      ..devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    when(() => session.isCurrentUserKeeper()).thenReturn(isKeeper);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformInfoProvider.overrideWithValue(const IosApp()),
          mediaPermissionAdapterProvider.overrideWithValue(
            adapter ?? FakeMediaPermissionAdapter(),
          ),
          authControllerProvider.overrideWith(
            () => FakeAuthController(
              testAuthenticatedState(slug: currentUserSlug),
            ),
          ),
          if (mutableState == null)
            currentSessionStateProvider.overrideWithValue(sessionState)
          else
            currentSessionStateProvider.overrideWith(
              (ref) => ref.watch(mutableState),
            ),
          admittedSessionParticipantIdentitiesProvider.overrideWith(
            () => TestAdmittedSessionParticipantIdentities({
              sessionState.roomState.keeper,
              ...admittedIdentities ??
                  sessionState.participantsList.map(
                    (participant) => participant.identity,
                  ),
            }),
          ),
          currentSessionProvider.overrideWith((ref) => session),
          isCurrentUserKeeperProvider.overrideWith((ref) => isKeeper),
          amNextSpeakerProvider.overrideWith((ref) {
            final state = ref.watch(currentSessionStateProvider);
            if (state == null) return false;
            return state.roomState.nextSpeaker.value == currentUserSlug;
          }),
          roomStatusProvider.overrideWith((ref) {
            final state = ref.watch(currentSessionStateProvider);
            return state?.roomState.status ?? RoomStatus.waitingRoom;
          }),
          hasKeeperProvider.overrideWith((ref) {
            final state = ref.watch(currentSessionStateProvider);
            return state?.hasKeeper ?? false;
          }),
          featuredParticipantProvider.overrideWith((ref) {
            final state = ref.watch(currentSessionStateProvider);
            return state?.featuredParticipant();
          }),
          speakingNextParticipantProvider.overrideWith((ref) {
            final state = ref.watch(currentSessionStateProvider);
            return state?.speakingNextParticipant();
          }),
          resolveCurrentScreenProvider.overrideWith((ref) {
            if (mutableState == null) return currentScreen;
            final state = ref.watch(mutableState);
            return state.roomState.status == RoomStatus.active &&
                    state.roomState.currentSpeaker.value == currentUserSlug
                ? RoomScreen.speaking
                : RoomScreen.listening;
          }),
          sessionMessagesProvider.overrideWith((ref) => const []),
        ],
        child: MaterialApp(
          home: SessionKeyboardShortcuts(
            child: Scaffold(
              body: mutableState == null
                  ? ListeningTurnScreen(session: _createTestSession())
                  : Consumer(
                      builder: (context, ref, child) {
                        return ref.watch(resolveCurrentScreenProvider) ==
                                RoomScreen.speaking
                            ? SpeakingTurnScreen(session: _createTestSession())
                            : ListeningTurnScreen(
                                session: _createTestSession(),
                              );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('ListeningTurn', () {
    Future<void> runOnDesktop(AsyncCallback body) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    group('participant grid', () {
      testWidgets(
        'keeps participants and controls separate across turn transitions',
        (tester) async {
          final participants = [
            testParticipant('user-1', name: 'Local', isLocal: true),
            _mockRemote('user-2', 'Second'),
            _mockRemote('user-3', 'Third'),
            _mockRemote('user-4', 'Fourth'),
            _mockRemote('user-5', 'Fifth'),
            _mockRemote('user-6', 'Sixth'),
            _mockRemote('keeper-1', 'Keeper'),
          ];
          final everyone = participants.map((p) => p.identity).toSet();
          // The seventh participant joins after the six-person waiting grid.
          final waitingParticipants = participants
              .where((p) => p.identity != 'user-6')
              .toList();
          SessionRoomState state(RoomStatus status, String speaker) =>
              _buildState(
                status: status,
                currentSpeaker: speaker,
                nextSpeaker: 'user-2',
                talkingOrder: const [
                  'keeper-1',
                  'user-1',
                  'user-2',
                  'user-3',
                  'user-4',
                  'user-5',
                  'user-6',
                ],
                participants: status == RoomStatus.waitingRoom
                    ? waitingParticipants
                    : participants,
              );
          final mutable =
              NotifierProvider<_MutableSessionState, SessionRoomState>(
                () => _MutableSessionState(
                  state(RoomStatus.waitingRoom, 'keeper-1'),
                ),
              );
          await pumpListeningTurn(
            tester,
            sessionState: state(RoomStatus.waitingRoom, 'keeper-1'),
            viewportSize: const Size(1600, 900),
            admittedIdentities: everyone,
            mutableState: mutable,
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(ListeningTurnScreen)),
          );

          Map<String, Rect> cards() => {
            for (final element in find.byType(ParticipantCard).evaluate())
              (element.widget as ParticipantCard).participant.identity: tester
                  .getRect(find.byWidget(element.widget)),
          };
          void checkGeometry(Set<String> identities) {
            final rects = cards();
            check(rects.keys.toSet()).deepEquals(identities);
            final controls = tester.getRect(find.byType(SessionActionBar));
            const bounds = Rect.fromLTWH(0, 0, 1600, 900);
            check(bounds.contains(controls.topLeft)).isTrue();
            check(
              controls.right <= bounds.right &&
                  controls.bottom <= bounds.bottom,
            ).isTrue();
            for (final rect in rects.values) {
              check(rect.width > 0 && rect.height > 0).isTrue();
              check(bounds.contains(rect.topLeft)).isTrue();
              check(
                rect.right <= bounds.right && rect.bottom <= bounds.bottom,
              ).isTrue();
              check(rect.overlaps(controls)).isFalse();
              for (final other in rects.values.where(
                (other) => !identical(other, rect),
              )) {
                check(rect.overlaps(other)).isFalse();
              }
            }
          }

          checkGeometry(everyone.difference({'user-6'}));

          container.read(mutable.notifier).value = state(
            RoomStatus.active,
            'keeper-1',
          );
          await tester.pump();
          checkGeometry(everyone);

          container.read(mutable.notifier).value = state(
            RoomStatus.active,
            'user-1',
          );
          await tester.pump();
          checkGeometry(everyone.difference({'user-1'}));
          final pass = tester.getRect(find.byType(ActionButton));
          check(
            pass.left >= 0 &&
                pass.top >= 0 &&
                pass.right <= 1600 &&
                pass.bottom <= 900,
          ).isTrue();
          check(
            pass.overlaps(tester.getRect(find.byType(SessionActionBar))),
          ).isFalse();
          for (final rect in cards().values) {
            check(rect.overlaps(pass)).isFalse();
          }

          container.read(mutable.notifier).value = state(
            RoomStatus.active,
            'keeper-1',
          );
          await tester.pump();
          checkGeometry(everyone);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
        // auto_size_text's _checkTextFits does not dispose its TextPainters.
        experimentalLeakTesting: LeakTesting.settings.withIgnored(
          classes: <String>['TextPainter'],
        ),
      );

      testWidgets(
        'preserves participant video elements across viewport changes',
        (tester) async {
          final state = _buildState(
            status: RoomStatus.active,
            keeper: 'keeper-1',
            currentSpeaker: 'keeper-1',
            participants: [
              _mockRemote('user-1', 'User One'),
              _mockRemote('user-2', 'User Two'),
              _mockRemote('keeper-1', 'Keeper'),
            ],
          );
          await pumpListeningTurn(
            tester,
            sessionState: state,
            viewportSize: const Size(1600, 900),
          );

          Element videoElement(String identity) => find
              .byType(ParticipantVideo)
              .evaluate()
              .singleWhere(
                (element) =>
                    (element.widget as ParticipantVideo).participant.identity ==
                    identity,
              );

          final initial = {
            for (final identity in ['user-1', 'user-2'])
              identity: videoElement(identity),
          };

          for (final size in [const Size(390, 844), const Size(1600, 900)]) {
            tester.view.physicalSize = size;
            await tester.pump();
            for (final entry in initial.entries) {
              check(videoElement(entry.key)).identicalTo(entry.value);
            }
          }

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );

      testWidgets('waiting applicants stay out of the Keeper grid', (
        tester,
      ) async {
        final state = _buildState(
          status: RoomStatus.waitingRoom,
          keeper: 'keeper-1',
          currentSpeaker: 'keeper-1',
          nextSpeaker: 'applicant',
          talkingOrder: const ['keeper-1', 'admitted', 'applicant'],
          participants: [
            _mockRemote('keeper-1', 'Keeper'),
            _mockRemote('admitted', 'Admitted'),
            _mockRemote('applicant', 'Applicant'),
          ],
        );
        await pumpListeningTurn(
          tester,
          sessionState: state,
          isKeeper: true,
          viewportSize: const Size(1600, 900),
          admittedIdentities: {'admitted'},
        );
        check(
          _participantGridIdentities(tester),
        ).deepEquals(['keeper-1', 'admitted']);
      });

      testWidgets(
        'keeps every participant visible without overlapping controls at grid boundaries',
        (tester) async {
          for (final participantCount in [1, 7, 12]) {
            final state = _buildState(
              status: RoomStatus.active,
              keeper: 'keeper-0',
              currentSpeaker: 'speaker-0',
              nextSpeaker: 'user-1',
              participants: _buildParticipantsWithLocal(
                localParticipant,
                participantCount,
              ),
            );

            await pumpListeningTurn(tester, sessionState: state);

            final cards = tester.widgetList<ParticipantCard>(
              find.byType(ParticipantCard),
            );
            check(
              cards.map((card) => card.participant.identity).toSet(),
            ).deepEquals(
              state.participantsList
                  .map((participant) => participant.identity)
                  .toSet(),
            );
            final controls = tester.getRect(find.byType(SessionActionBar));
            final bounds =
                Offset.zero &
                (tester.view.physicalSize / tester.view.devicePixelRatio);
            final rects = [
              for (final card in cards) tester.getRect(find.byWidget(card)),
            ];
            for (var index = 0; index < rects.length; index++) {
              final rect = rects[index];
              check(rect.width > 0 && rect.height > 0).isTrue();
              check(bounds.contains(rect.topLeft)).isTrue();
              check(
                rect.right <= bounds.right && rect.bottom <= bounds.bottom,
              ).isTrue();
              check(rect.overlaps(controls)).isFalse();
              for (final other in rects.skip(index + 1)) {
                check(rect.overlaps(other)).isFalse();
              }
            }
            check(tester.takeException()).isNull();

            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          }
        },
      );

      testWidgets('updates participant order when talking order changes', (
        tester,
      ) async {
        final participants = [
          _mockRemote('user-1', 'User One'),
          _mockRemote('user-2', 'User Two'),
          _mockRemote('user-3', 'User Three'),
          _mockRemote('keeper-1', 'Keeper'),
        ];

        final initialState = _buildState(
          status: RoomStatus.active,
          keeper: 'keeper-1',
          currentSpeaker: 'keeper-1',
          nextSpeaker: 'user-2',
          talkingOrder: const ['keeper-1', 'user-2', 'user-3', 'user-1'],
          participants: participants,
        );

        await pumpListeningTurn(tester, sessionState: initialState);
        check(
          _participantGridIdentities(tester),
        ).deepEquals(const ['user-2', 'user-3', 'user-1']);

        final reorderedState = _buildState(
          status: RoomStatus.active,
          keeper: 'keeper-1',
          currentSpeaker: 'keeper-1',
          nextSpeaker: 'user-3',
          talkingOrder: const ['keeper-1', 'user-3', 'user-1', 'user-2'],
          participants: participants,
        );

        await pumpListeningTurn(tester, sessionState: reorderedState);
        check(
          _participantGridIdentities(tester),
        ).deepEquals(const ['user-3', 'user-1', 'user-2']);
      });

      testWidgets('places late-joining participant first when they are next', (
        tester,
      ) async {
        // Simulates a late joiner (e.g. Gianni) who is assigned as nextSpeaker
        // by the server but is not yet the next person in talkingOrder.
        // The keeper is speaking, so they are excluded from the grid.
        final participants = [
          _mockRemote('user-1', 'Alice'),
          _mockRemote('user-2', 'Bob'),
          _mockRemote('gianni', 'Gianni'),
          _mockRemote('keeper-1', 'Keeper'),
        ];

        final state = _buildState(
          status: RoomStatus.active,
          keeper: 'keeper-1',
          currentSpeaker: 'keeper-1',
          nextSpeaker: 'gianni',
          talkingOrder: const ['keeper-1', 'user-1', 'user-2'],
          participants: participants,
        );

        await pumpListeningTurn(tester, sessionState: state);

        // Gianni should appear first because nextSpeaker points to him,
        // even though talkingOrder's next-in-line after keeper-1 is user-1.
        // The remaining participants follow in talking order (user-1, user-2).
        check(
          _participantGridIdentities(tester),
        ).deepEquals(const ['gianni', 'user-1', 'user-2']);
      });
    });

    group('waitingRoom status without keeper', () {
      testWidgets('shows the waiting state for a non-keeper', (tester) async {
        final state = _buildState(
          status: RoomStatus.waitingRoom,
          keeper: 'keeper-1',
          participants: [
            _mockRemote('user-1', 'User One'),
            _mockRemote('user-2', 'User Two'),
          ],
        );

        await pumpListeningTurn(tester, sessionState: state);

        check(
          tester.widgetList(find.text('Waiting for the Keeper to join')),
        ).length.equals(1);
      });
    });

    group('waitingRoom status with keeper', () {
      testWidgets('shows the keeper waiting state', (tester) async {
        final state = _buildState(status: RoomStatus.waitingRoom);

        await pumpListeningTurn(tester, sessionState: state, isKeeper: true);

        check(
          tester.widgetList(find.text('Your session is about to start')),
        ).length.equals(1);
      });

      testWidgets('fits grounding tips above the controls on a small '
          'landscape phone', (tester) async {
        const size = Size(667, 375);

        await pumpListeningTurn(
          tester,
          sessionState: _buildState(status: RoomStatus.waitingRoom),
          viewportSize: size,
        );

        check(tester.takeException()).isNull();
        final tip = find.bySemanticsLabel(RegExp('^Tip: '));
        check(tip.evaluate()).length.equals(1);
        final tipRect = tester.getRect(tip);
        final controls = tester.getRect(find.byType(SessionActionBar));
        for (final rect in [tipRect, controls]) {
          check(rect.top >= 0 && rect.bottom <= size.height).isTrue();
        }
        check(tipRect.overlaps(controls)).isFalse();
      });

      testWidgets('drops grounding tips instead of overflowing on a small '
          'landscape phone at large text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await pumpListeningTurn(
          tester,
          sessionState: _buildState(status: RoomStatus.waitingRoom),
          viewportSize: const Size(667, 375),
        );

        check(tester.takeException()).isNull();
        check(find.byType(GroundingMarquee).evaluate()).isEmpty();
        check(find.byType(SessionActionBar).evaluate()).length.equals(1);
      });
    });

    group('session action bar', () {
      testWidgets('shows reaction control and toggles mic/camera', (
        tester,
      ) async {
        final state = _buildState(status: RoomStatus.active);

        await pumpListeningTurn(tester, sessionState: state);

        check(
          tester.widgetList(find.bySemanticsLabel('Microphone off')),
        ).length.equals(1);
        check(
          tester.widgetList(find.bySemanticsLabel('Camera off')),
        ).length.equals(1);
        check(
          tester.widgetList(find.bySemanticsLabel('Chat')),
        ).length.equals(1);
        check(
          tester.widgetList(find.bySemanticsLabel('Send reaction')),
        ).length.equals(1);

        await tester.tap(find.bySemanticsLabel('Microphone off'));
        await tester.pumpAndSettle();
        check(tester.widgetList(find.text('Unmute Anyway'))).length.equals(1);
        await tester.tap(find.text('Unmute Anyway'));
        await tester.pumpAndSettle();
        check(session.mockLocalMedia.microphoneCommands).deepEquals([true]);

        await tester.tap(find.bySemanticsLabel('Camera off'));
        await tester.pump();
        check(session.mockLocalMedia.cameraCommands).deepEquals([true]);
      });

      testWidgets('unmute confirmation returns when the keeper returns', (
        tester,
      ) async {
        final away = _buildState(
          participants: [
            _mockRemote('user-1', 'User One'),
            _mockRemote('speaker-1', 'Speaker One'),
          ],
        );
        final returned = _buildState();
        final mutable =
            NotifierProvider<_MutableSessionState, SessionRoomState>(
              () => _MutableSessionState(away),
            );
        await pumpListeningTurn(
          tester,
          sessionState: away,
          mutableState: mutable,
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ListeningTurnScreen)),
        );

        try {
          await tester.tap(find.bySemanticsLabel('Microphone off'));
          await tester.pump();
          check(tester.widgetList(find.text('Unmute Anyway'))).isEmpty();
          check(session.mockLocalMedia.microphoneCommands).deepEquals([true]);

          await tester.tap(find.bySemanticsLabel('Microphone on'));
          await tester.pump();
          check(
            session.mockLocalMedia.microphoneCommands,
          ).deepEquals([true, false]);

          when(() => session.state).thenReturn(returned);
          container.read(mutable.notifier).value = returned;
          await tester.pump();
          await tester.tap(find.bySemanticsLabel('Microphone off'));
          await tester.pumpAndSettle();
          check(tester.widgetList(find.text('Unmute Anyway'))).length.equals(1);
          check(
            session.mockLocalMedia.microphoneCommands,
          ).deepEquals([true, false]);
          await tester.tap(find.text('Unmute Anyway'));
          await tester.pumpAndSettle();
          check(
            session.mockLocalMedia.microphoneCommands,
          ).deepEquals([true, false, true]);
        } finally {
          if (find.text('Stay Muted').evaluate().isNotEmpty) {
            await tester.tap(find.text('Stay Muted'));
            await tester.pumpAndSettle();
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      });

      testWidgets('X13: a refused unmute explains the fix', (tester) async {
        final state = _buildState(status: RoomStatus.active);
        session.mockLocalMedia.onMicrophoneCommand = (enabled) async {
          if (enabled) throw Exception('NotAllowedError');
        };

        await pumpListeningTurn(tester, sessionState: state);
        await tester.tap(find.bySemanticsLabel('Microphone off'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Unmute Anyway'));
        await tester.pumpAndSettle();

        check(find.byType(MediaRecoveryDialog).evaluate()).length.equals(1);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        check(
          tester.widgetList(
            find.bySemanticsLabel('Microphone off, needs attention'),
          ),
        ).length.equals(1);
      });

      testWidgets('X7: the camera shortcut explains a refused camera', (
        tester,
      ) async {
        await runOnDesktop(() async {
          await pumpListeningTurn(
            tester,
            sessionState: _buildState(status: RoomStatus.active),
            adapter: FakeMediaPermissionAdapter(
              camera: MediaPermission.blocked,
            ),
          );
          await tester.pumpAndSettle();

          await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
          await tester.pumpAndSettle();

          verifyNever(() => devices.turnOn(MediaKind.camera));
          check(find.byType(MediaRecoveryDialog).evaluate()).length.equals(1);
        });
      });

      testWidgets('responds to desktop keyboard shortcuts', (tester) async {
        await runOnDesktop(() async {
          final state = _buildState(status: RoomStatus.active);

          await pumpListeningTurn(tester, sessionState: state);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();
          verify(() => devices.turnOn(MediaKind.microphone)).called(1);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
          await tester.pump();
          verify(() => devices.turnOn(MediaKind.camera)).called(1);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
          await tester.pump();
          verify(
            () => messaging.sendReaction(EmojiBar.defaultEmojis[0]),
          ).called(1);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
          await tester.pump();
          verify(
            () => messaging.sendReaction(EmojiBar.defaultEmojis[1]),
          ).called(1);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
          await tester.pump();
          verify(
            () => messaging.sendReaction(EmojiBar.defaultEmojis[2]),
          ).called(1);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
          await tester.pump();
          verify(
            () => messaging.sendReaction(EmojiBar.defaultEmojis[3]),
          ).called(1);
        });
      });

      testWidgets('ignores modified shortcuts on desktop', (tester) async {
        await runOnDesktop(() async {
          final state = _buildState(status: RoomStatus.active);

          await pumpListeningTurn(tester, sessionState: state);

          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pump();

          await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
          await tester.pump();
          await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
          await tester.pump();

          await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
          await tester.pump();
          await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
          await tester.pump();

          verifyNever(() => devices.turnOn(MediaKind.microphone));
          verifyNever(() => devices.turnOn(MediaKind.camera));
          verifyNever(() => messaging.sendReaction(any()));
        });
      });

      testWidgets('does not trigger shortcuts on inactive room screens', (
        tester,
      ) async {
        await runOnDesktop(() async {
          final state = _buildState(status: RoomStatus.active);

          await pumpListeningTurn(
            tester,
            sessionState: state,
            currentScreen: RoomScreen.error,
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
          await tester.pump();

          verifyNever(() => devices.turnOn(MediaKind.microphone));
          verifyNever(() => messaging.sendReaction(any()));
        });
      });
    });
  });
}
