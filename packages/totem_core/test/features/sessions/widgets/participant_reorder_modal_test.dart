import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_roster.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';

import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/participant_reorder_modal.dart';
import 'package:totem_core/features/sessions/widgets/session_panels.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';

import '../media/test_participants.dart';
import '../session_test_mocks.dart';

class _TestRoster extends KeeperAdmissionRoster {
  _TestRoster(this.result);

  final FutureOr<KeeperAdmissionRosterStore> result;

  @override
  Future<KeeperAdmissionRosterStore> build(
    String sessionSlug,
    String keeperIdentity,
  ) async => await result;
}

class _TestSessionKeeperController extends SessionKeeperController {
  _TestSessionKeeperController(this.onReorder);

  final AsyncValueSetter<List<String>> onReorder;

  @override
  void build(SessionController session) {}

  @override
  Future<void> reorder(List<String> order) => onReorder(order);
}

class _ReorderTestHarness {
  _ReorderTestHarness({
    required this.session,
    required this.reorder,
    required this.reorderedOrders,
    required this.sessionState,
    required this.participantIds,
  });

  final MockSessionController session;
  final AsyncValueSetter<List<String>> reorder;
  final List<List<String>> reorderedOrders;
  final MockSessionRoomState sessionState;
  final List<String> participantIds;
}

_ReorderTestHarness _createHarness({
  required List<String> participantIds,
  required RoomState roomState,
  required String speakingNow,
  AsyncValueSetter<List<String>>? reorderHandler,
}) {
  final session = MockSessionController();
  final reorderedOrders = <List<String>>[];
  Future<void> reorder(List<String> order) async {
    reorderedOrders.add(order);
    await reorderHandler?.call(order);
  }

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

  when(() => sessionState.roomState).thenReturn(roomState);
  when(() => sessionState.speakingNow).thenReturn(speakingNow);
  when(() => sessionState.participantsList).thenReturn(participantList);
  when(
    () => sessionState.participants,
  ).thenReturn(ParticipantsState(participants: participantList));

  return _ReorderTestHarness(
    session: session,
    reorder: reorder,
    reorderedOrders: reorderedOrders,
    sessionState: sessionState,
    participantIds: participantIds,
  );
}

Future<void> _pumpReorderWidget(
  WidgetTester tester,
  _ReorderTestHarness harness, {
  required Widget child,
  Set<String>? admittedIdentities,
  List<Override> extraOverrides = const <Override>[],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...extraOverrides,
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        sessionKeeperControllerProvider(
          harness.session,
        ).overrideWith(() => _TestSessionKeeperController(harness.reorder)),
        keeperAdmissionRosterProvider('test-session', 'keeper-1').overrideWith(
          () => _TestRoster(
            KeeperAdmissionRosterStore()
              ..replace(admittedIdentities ?? harness.participantIds, 0),
          ),
        ),
        admittedSessionParticipantIdentitiesProvider.overrideWithValue(
          admittedIdentities ?? harness.participantIds.toSet(),
        ),
      ],
      child: child,
    ),
  );
  await tester.pump();
}

/// Mounts the panel as the room's selected Reorder Participants panel.
Future<ProviderContainer> _pumpOpenReorderPanel(
  WidgetTester tester,
  _ReorderTestHarness harness,
) async {
  await _pumpReorderWidget(
    tester,
    harness,
    child: MaterialApp(
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) =>
              ref.watch(
                    sessionPresentationProvider.select((state) => state.panel),
                  ) ==
                  SessionPanel.reorder
              ? const ParticipantReorderWidget()
              : const SizedBox.shrink(),
        ),
      ),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Consumer)),
    listen: false,
  );
  container
      .read(sessionPresentationProvider.notifier)
      .openPanel(SessionPanel.reorder);
  await tester.pumpAndSettle();
  check(
    tester
        .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Save'))
        .onPressed,
  ).isNotNull();
  return container;
}

SessionPanel _selectedPanel(ProviderContainer container) =>
    container.read(sessionPresentationProvider).panel;

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(TrackSource.camera);
    registerFallbackValue(<String>[]);
  });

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

    final handle = find.bySemanticsLabel('Drag to reorder User 3');
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 120));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final captured = harness.reorderedOrders.single;

    check(captured.first).equals('keeper-1');
    check(
      captured.toSet(),
    ).deepEquals({'keeper-1', 'user-1', 'user-2', 'user-3'});
    check(
      captured,
    ).not((it) => it.equals(['keeper-1', 'user-1', 'user-2', 'user-3']));
  });

  testWidgets('without session state shows the empty panel and closes', (
    tester,
  ) async {
    final session = MockSessionController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentSessionProvider.overrideWith((ref) => session),
          currentSessionStateProvider.overrideWith((ref) => null),
          admittedSessionParticipantIdentitiesProvider.overrideWithValue(
            <String>{},
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ParticipantReorderWidget()),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ParticipantReorderWidget)),
      listen: false,
    );
    container
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.reorder);
    await tester.pump();

    check(find.text('Reorder Participants').evaluate()).length.equals(1);
    check(find.text('No participants to reorder').evaluate()).length.equals(1);

    await tester.tap(find.byTooltip('Close reorder participants'));
    await tester.pump();
    check(_selectedPanel(container)).equals(SessionPanel.none);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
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
    final roster = KeeperAdmissionRosterStore();
    final rosterOverride = keeperAdmissionRosterProvider(
      'test-session',
      'keeper-1',
    ).overrideWith(() => _TestRoster(roster));
    final container = ProviderContainer(
      overrides: [
        rosterOverride,
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        sessionKeeperControllerProvider(
          harness.session,
        ).overrideWith(() => _TestSessionKeeperController(harness.reorder)),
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
      roster.replace(identities, 0);
      container.updateOverrides([
        rosterOverride,
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        sessionKeeperControllerProvider(
          harness.session,
        ).overrideWith(() => _TestSessionKeeperController(harness.reorder)),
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
    final captured = harness.reorderedOrders.single;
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
    final completer = Completer<KeeperAdmissionRosterStore>();
    final rosterOverride = keeperAdmissionRosterProvider(
      'test-session',
      'keeper-1',
    ).overrideWith(() => _TestRoster(completer.future));
    final container = ProviderContainer(
      overrides: [
        currentSessionProvider.overrideWith((ref) => harness.session),
        currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
        sessionKeeperControllerProvider(
          harness.session,
        ).overrideWith(() => _TestSessionKeeperController(harness.reorder)),
        rosterOverride,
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
    check(harness.reorderedOrders).isEmpty();

    completer.complete(
      KeeperAdmissionRosterStore()
        ..replace(['user-1', 'user-2'], 1, awaitingReadiness: ['user-2']),
    );
    await tester.pump();
    check(saveEnabled()).isFalse();
    container.updateOverrides([
      currentSessionProvider.overrideWith((ref) => harness.session),
      currentSessionStateProvider.overrideWith((ref) => harness.sessionState),
      sessionKeeperControllerProvider(
        harness.session,
      ).overrideWith(() => _TestSessionKeeperController(harness.reorder)),
      rosterOverride,
      admittedSessionParticipantIdentitiesProvider.overrideWithValue({
        'keeper-1',
        'user-1',
      }),
    ]);
    await tester.pump();
    check(saveEnabled()).isTrue();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final captured = harness.reorderedOrders.single;
    check(captured).deepEquals(['keeper-1', 'user-1']);
  });

  testWidgets('hides unadmitted participants from the reorder picker', (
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

    await _pumpReorderWidget(
      tester,
      harness,
      admittedIdentities: {'keeper-1', 'user-1'},
      child: const MaterialApp(
        home: Scaffold(body: ParticipantReorderWidget()),
      ),
    );

    check(tester.widgetList(find.byKey(const ValueKey('user-1')))).isNotEmpty();
    check(tester.widgetList(find.byKey(const ValueKey('user-2')))).isEmpty();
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

  testWidgets('shows room display names when profiles cannot be loaded', (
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

    await _pumpReorderWidget(
      tester,
      harness,
      extraOverrides: [
        userProfileProvider.overrideWith(
          (ref, slug) => Future.error(StateError('No profile for $slug')),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: ParticipantReorderWidget()),
      ),
    );
    await tester.pump();

    for (final name in ['Keeper', 'User 1', 'User 2']) {
      check(tester.widgetList(find.text(name))).length.equals(1);
    }
    for (final identity in ['keeper-1', 'user-1', 'user-2']) {
      check(tester.widgetList(find.text(identity))).isEmpty();
    }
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
    check(harness.reorderedOrders).length.equals(1);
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

    when(harness.session.isCurrentUserKeeper).thenReturn(true);

    final container = await _pumpOpenReorderPanel(tester, harness);

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    await tester.tap(find.text('Save'));
    await tester.pump();

    check(tester.widgetList(find.byType(LoadingIndicator))).length.equals(1);

    check(_selectedPanel(container)).equals(SessionPanel.reorder);

    // Escape and back can't close the panel while the save is in flight.
    final ref =
        tester.element(find.byType(ParticipantReorderWidget)) as WidgetRef;
    check(closeDockedSessionPanel(ref)).isTrue();
    await tester.pump();
    check(_selectedPanel(container)).equals(SessionPanel.reorder);
    check(find.text('Reorder Participants').evaluate()).length.equals(1);

    reorderCompleter.complete();
    await tester.pumpAndSettle();

    check(_selectedPanel(container)).equals(SessionPanel.none);
    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(0);
    check(harness.reorderedOrders).length.equals(1);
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

    final container = await _pumpOpenReorderPanel(tester, harness);

    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    check(_selectedPanel(container)).equals(SessionPanel.none);
    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(0);
    check(harness.reorderedOrders).isEmpty();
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

    final container = await _pumpOpenReorderPanel(tester, harness);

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
    check(_selectedPanel(container)).equals(SessionPanel.reorder);
    check(
      tester.widgetList(find.text('Reorder Participants')),
    ).length.equals(1);
    check(harness.reorderedOrders).length.equals(1);
  });
}
