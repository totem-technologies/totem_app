import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/participant_reorder_modal.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';

import '../controllers/core/session_controller_mock.dart';
import '../media/test_participants.dart';
import '../session_test_mocks.dart';
import '../transport/fake_session_transport.dart';

class _TestAdmission extends FakeAdmissionService {
  Set<String>? recipients;

  @override
  Set<String>? get serverDataRecipients => recipients;

  @override
  Set<String> get admittedIdentities => recipients ?? const {};
}

class _TestSession extends MockSessionController {
  final _TestAdmission _admission = _TestAdmission();
  FakeSessionTransport? connectedTransport;

  @override
  _TestAdmission get admission => _admission;

  @override
  FakeSessionTransport? get transport => connectedTransport;
}

class _ReorderTestHarness {
  _ReorderTestHarness({
    required this.session,
    required this.keeper,
    required this.sessionState,
    required this.participantIds,
  });

  final _TestSession session;
  final MockSessionKeeperController keeper;
  final MockSessionRoomState sessionState;
  final List<String> participantIds;
}

_ReorderTestHarness _createHarness({
  required List<String> participantIds,
  required RoomState roomState,
  required String speakingNow,
  AsyncValueSetter<List<String>>? reorderHandler,
}) {
  final session = _TestSession()..admission.recipients = participantIds.toSet();
  final keeper = MockSessionKeeperController();
  final sessionState = MockSessionRoomState();
  final participantList = [
    for (final id in participantIds)
      testParticipant(
        id,
        name: switch (id) {
          'keeper-1' => 'Keeper',
          _ => 'User ${id.split('-').last}',
        },
      ),
  ];

  when(() => session.keeper).thenReturn(keeper);
  when(() => sessionState.roomState).thenReturn(roomState);
  when(() => sessionState.speakingNow).thenReturn(speakingNow);
  when(() => sessionState.participantsList).thenReturn(participantList);
  when(
    () => sessionState.participants,
  ).thenReturn(ParticipantsState(participants: participantList));
  when(() => keeper.reorder(any())).thenAnswer((invocation) async {
    final order = invocation.positionalArguments.first as List<String>;
    if (reorderHandler != null) {
      await reorderHandler(order);
    }
  });

  return _ReorderTestHarness(
    session: session,
    keeper: keeper,
    sessionState: sessionState,
    participantIds: participantIds,
  );
}

Future<void> _pumpReorderWidget(
  WidgetTester tester,
  _ReorderTestHarness harness, {
  required Widget child,
  Set<String>? admittedIdentities,
}) async {
  harness.session.admission.recipients =
      admittedIdentities ?? harness.participantIds.toSet();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        admittedSessionParticipantIdentitiesProvider.overrideWithValue(
          admittedIdentities ?? harness.participantIds.toSet(),
        ),
      ],
      child: child,
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(TrackSource.camera);
    registerFallbackValue(<String>[]);
  });

  testWidgets(
    'keeps admitted offline order entries but hides waiting and restricted connected entries',
    (tester) async {
      const roomState = RoomState(
        sessionSlug: 'test-session',
        version: 1,
        status: RoomStatus.waitingRoom,
        turnState: TurnState.idle,
        statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
        talkingOrder: [
          'keeper-1',
          'user-1',
          'offline-admitted',
          'restricted-connected',
          'waiting-connected',
        ],
        keeper: 'keeper-1',
        roundNumber: 1,
      );
      final harness = _createHarness(
        participantIds: ['keeper-1', 'user-1'],
        roomState: roomState,
        speakingNow: 'keeper-1',
      );
      final transport = FakeSessionTransport()
        ..participants = [
          for (final identity in [
            'keeper-1',
            'user-1',
            'restricted-connected',
            'waiting-connected',
          ])
            ParticipantInfo(
              sid: identity,
              identity: identity,
              name: identity,
              canPublish:
                  identity != 'restricted-connected' &&
                  identity != 'waiting-connected',
              canSubscribe:
                  identity != 'restricted-connected' &&
                  identity != 'waiting-connected',
              canPublishData:
                  identity != 'restricted-connected' &&
                  identity != 'waiting-connected',
            ),
        ];

      harness.session.connectedTransport = transport;
      addTearDown(transport.dispose);
      await _pumpReorderWidget(
        tester,
        harness,
        admittedIdentities: {
          'keeper-1',
          'user-1',
          'offline-admitted',
          'restricted-connected',
        },
        child: const MaterialApp(
          home: Scaffold(body: ParticipantReorderWidget()),
        ),
      );

      check(
        find.byType(ReorderableDragStartListener).evaluate().length,
      ).equals(2);
      check(find.text('offline-admitted').evaluate()).isNotEmpty();
      check(find.text('restricted-connected').evaluate()).isEmpty();
      check(find.text('waiting-connected').evaluate()).isEmpty();
    },
  );

  testWidgets('save sends reordered identities with keeper first', (
    tester,
  ) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2', 'user-3'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2', 'user-3'],
      roomState: roomState,
      speakingNow: 'keeper-1',
    );

    await _pumpReorderWidget(
      tester,
      harness,
      child: const MaterialApp(
        home: Scaffold(body: ParticipantReorderWidget()),
      ),
    );

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    final handle = find.byType(ReorderableDragStartListener).at(2);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 120));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final captured =
        verify(() => harness.keeper.reorder(captureAny())).captured.single
            as List<String>;

    check(captured.first).equals('keeper-1');
    check(
      captured.toSet(),
    ).deepEquals({'keeper-1', 'user-1', 'user-2', 'user-3'});
    check(
      captured,
    ).not((it) => it.equals(['keeper-1', 'user-1', 'user-2', 'user-3']));
  });

  testWidgets('updates the order as participants are admitted while open', (
    tester,
  ) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: [
        'keeper-1',
        'user-1',
        'user-2',
        'user-3',
        'user-4',
        'user-5',
      ],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final harness = _createHarness(
      participantIds: [
        'keeper-1',
        'user-1',
        'user-2',
        'user-3',
        'user-4',
        'user-5',
      ],
      roomState: roomState,
      speakingNow: 'keeper-1',
    );
    harness.session.admission.recipients = {};
    final container = ProviderContainer(
      overrides: [
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        admittedSessionParticipantIdentitiesProvider.overrideWithValue(
          <String>{},
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ParticipantReorderWidget()),
        ),
      ),
    );
    check(tester.widgetList(find.text('Save'))).isEmpty();

    void admit(Set<String> identities) {
      harness.session.admission.recipients = identities;
      container.updateOverrides([
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        admittedSessionParticipantIdentitiesProvider.overrideWithValue(
          identities,
        ),
      ]);
    }

    admit({'keeper-1', 'user-1', 'user-2', 'user-3'});
    await tester.pump();
    final handle = find.byType(ReorderableDragStartListener).at(2);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 120));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();

    admit({'keeper-1', 'user-1', 'user-2', 'user-3', 'user-4'});
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final captured =
        verify(() => harness.keeper.reorder(captureAny())).captured.single
            as List<String>;
    check(
      captured,
    ).deepEquals(['keeper-1', 'user-3', 'user-1', 'user-2', 'user-4']);
  });

  testWidgets('save waits for the roster and its visible admissions', (
    tester,
  ) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2'],
      roomState: roomState,
      speakingNow: 'keeper-1',
    );
    harness.session.admission.recipients = null;
    final container = ProviderContainer(
      overrides: [
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        admittedSessionParticipantIdentitiesProvider.overrideWithValue({
          'keeper-1',
        }),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ParticipantReorderWidget()),
        ),
      ),
    );
    bool saveEnabled() =>
        tester
            .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Save'))
            .onPressed !=
        null;
    check(saveEnabled()).isFalse();
    verifyNever(() => harness.keeper.reorder(any()));

    harness.session.admission.recipients = {'user-1'};
    await tester.pump();
    check(saveEnabled()).isFalse();
    container.updateOverrides([
      currentSessionProvider.overrideWith((ref) => harness.session),
      currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
      admittedSessionParticipantIdentitiesProvider.overrideWithValue({
        'keeper-1',
        'user-1',
      }),
    ]);
    await tester.pump();
    check(saveEnabled()).isTrue();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final captured =
        verify(() => harness.keeper.reorder(captureAny())).captured.single
            as List<String>;
    check(captured).deepEquals(['keeper-1', 'user-1']);
  });

  testWidgets('includes retained members and hides unadmitted participants', (
    tester,
  ) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2', 'user-3'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2'],
      roomState: roomState,
      speakingNow: 'keeper-1',
    );

    await _pumpReorderWidget(
      tester,
      harness,
      admittedIdentities: {'keeper-1', 'user-1', 'user-3'},
      child: const MaterialApp(
        home: Scaffold(body: ParticipantReorderWidget()),
      ),
    );

    check(tester.widgetList(find.byKey(const ValueKey('user-1')))).isNotEmpty();
    check(tester.widgetList(find.byKey(const ValueKey('user-2')))).isEmpty();
    check(tester.widgetList(find.byKey(const ValueKey('user-3')))).isNotEmpty();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final captured =
        verify(() => harness.keeper.reorder(captureAny())).captured.single
            as List<String>;
    check(captured).deepEquals(['keeper-1', 'user-1', 'user-3']);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('keeps the keeper visually pinned above reordered items', (
    tester,
  ) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2', 'user-3'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2', 'user-3'],
      roomState: roomState,
      speakingNow: 'keeper-1',
    );

    await _pumpReorderWidget(
      tester,
      harness,
      child: const MaterialApp(
        home: Scaffold(body: ParticipantReorderWidget()),
      ),
    );

    final handle = find.byType(ReorderableDragStartListener).at(0);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 120));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();

    final keeperFinder = find.text('Keeper').evaluate().isNotEmpty
        ? find.text('Keeper')
        : find.text('keeper-1');
    final firstParticipantFinder = find.text('User 1').evaluate().isNotEmpty
        ? find.text('User 1')
        : find.text('user-1');

    final keeperTop = tester.getTopLeft(keeperFinder).dy;
    final firstParticipantTop = tester.getTopLeft(firstParticipantFinder).dy;

    check(keeperTop).isLessThan(firstParticipantTop);
  });

  testWidgets('save shows loading until reorder completes', (tester) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final reorderCompleter = Completer<void>();

    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2'],
      roomState: roomState,
      speakingNow: 'keeper-1',
      reorderHandler: (order) => reorderCompleter.future,
    );

    await _pumpReorderWidget(
      tester,
      harness,
      child: const MaterialApp(
        home: Scaffold(body: ParticipantReorderWidget()),
      ),
    );

    await tester.tap(find.text('Save'));
    await tester.pump();

    check(tester.widgetList(find.byType(LoadingIndicator))).length.equals(1);

    reorderCompleter.complete();
    await tester.pumpAndSettle();

    check(tester.widgetList(find.byType(LoadingIndicator))).length.equals(0);
    verify(() => harness.keeper.reorder(any())).called(1);
  });

  testWidgets('save closes the modal after reorder completes', (tester) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );
    final reorderCompleter = Completer<void>();

    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2'],
      roomState: roomState,
      speakingNow: 'keeper-1',
      reorderHandler: (order) => reorderCompleter.future,
    );

    await tester.binding.setSurfaceSize(const Size(900, 1000));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await _pumpReorderWidget(
      tester,
      harness,
      child: MaterialApp(
        home: Navigator(
          onGenerateRoute: (settings) {
            return MaterialPageRoute<void>(
              builder: (routeContext) {
                return Scaffold(
                  body: Builder(
                    builder: (context) {
                      return Center(
                        child: ElevatedButton(
                          onPressed: () {
                            showParticipantReorderModals(context);
                          },
                          child: const Text('Open reorder modal'),
                        ),
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open reorder modal'));
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    await tester.tap(find.text('Save'));
    await tester.pump();

    check(tester.widgetList(find.byType(LoadingIndicator))).length.equals(1);

    reorderCompleter.complete();
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(0);
    verify(() => harness.keeper.reorder(any())).called(1);
  });

  testWidgets('cancel closes the modal without saving', (tester) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );

    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2'],
      roomState: roomState,
      speakingNow: 'keeper-1',
    );

    await tester.binding.setSurfaceSize(const Size(900, 1000));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await _pumpReorderWidget(
      tester,
      harness,
      child: MaterialApp(
        home: Navigator(
          onGenerateRoute: (settings) {
            return MaterialPageRoute<void>(
              builder: (routeContext) {
                return Scaffold(
                  body: Builder(
                    builder: (context) {
                      return Center(
                        child: ElevatedButton(
                          onPressed: () {
                            showParticipantReorderModals(context);
                          },
                          child: const Text('Open reorder modal'),
                        ),
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open reorder modal'));
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(0);
    verifyNever(() => harness.keeper.reorder(any()));
  });

  testWidgets('save failure shows error dialog and keeps modal open', (
    tester,
  ) async {
    const roomState = RoomState(
      sessionSlug: 'test-session',
      version: 1,
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: ['keeper-1', 'user-1', 'user-2'],
      keeper: 'keeper-1',
      roundNumber: 1,
    );

    final harness = _createHarness(
      participantIds: ['keeper-1', 'user-1', 'user-2'],
      roomState: roomState,
      speakingNow: 'keeper-1',
      reorderHandler: (order) async {
        throw Exception('reorder failed');
      },
    );

    await tester.binding.setSurfaceSize(const Size(900, 1000));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await _pumpReorderWidget(
      tester,
      harness,
      child: MaterialApp(
        home: Navigator(
          onGenerateRoute: (settings) {
            return MaterialPageRoute<void>(
              builder: (routeContext) {
                return Scaffold(
                  body: Builder(
                    builder: (context) {
                      return Center(
                        child: ElevatedButton(
                          onPressed: () {
                            showParticipantReorderModals(context);
                          },
                          child: const Text('Open reorder modal'),
                        ),
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open reorder modal'));
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    check(
      tester.widgetList(find.text('Error Reordering Participants')),
    ).length.equals(1);
    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    await tester.tap(find.text('OK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    check(
      tester.widgetList(find.text('Error Reordering Participants')),
    ).length.equals(0);
    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);
    verify(() => harness.keeper.reorder(any())).called(1);
  });
}
