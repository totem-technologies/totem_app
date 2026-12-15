import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/repositories/user_repository.dart';

import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/banned_participants_modal.dart';

import 'package:totem_test_support/fake_auth_controller.dart';
import '../session_test_mocks.dart';

final _keepers = Expando<SessionKeeperController>();

RoomState _roomState(List<String> banned) => RoomState(
  sessionSlug: 'test-session',
  version: 1,
  status: RoomStatus.waitingRoom,
  turnState: TurnState.idle,
  statusDetail: const RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
  talkingOrder: const [],
  keeper: 'keeper-1',
  bannedParticipants: banned,
  roundNumber: 1,
);

typedef _Layout = ({String name, Size size, bool sheet});

const List<_Layout> _layouts = [
  (name: 'phone sheet', size: Size(400, 800), sheet: true),
  (name: 'desktop panel', size: Size(1600, 1000), sheet: false),
];

Widget _bannedHost(Widget child) => ProviderScope(
  overrides: [
    userProfileProvider.overrideWith(
      (ref, slug) => Future.syncValue(
        PublicUserSchema(
          slug: Omittable(slug),
          name: Omittable('User $slug'),
          profileAvatarType: ProfileAvatarTypeEnum.td,
          dateCreated: DateTime(2024),
          circleCount: const Omittable(0),
        ),
      ),
    ),
  ],
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  late MockSessionController session;
  late MockSessionKeeperController keeper;
  late MockSessionRoomState sessionState;

  setUp(() {
    session = MockSessionController();
    keeper = MockSessionKeeperController();
    sessionState = MockSessionRoomState();
    _keepers[session] = keeper;
    when(() => session.state).thenReturn(sessionState);
  });

  Future<ProviderContainer> pumpPanel(
    WidgetTester tester, {
    required List<String> banned,
    required _Layout layout,
  }) async {
    when(() => sessionState.roomState).thenReturn(_roomState(banned));
    await tester.binding.setSurfaceSize(layout.size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.unauthenticated()),
          ),
          currentSessionProvider.overrideWith((ref) => session),
          sessionKeeperControllerProvider(session).overrideWith(
            () => SessionKeeperControllerNotifierMock(_keepers[session]!),
          ),
          currentSessionStateProvider.overrideWith((ref) => sessionState),
          userProfileProvider.overrideWith(
            (ref, slug) => Future.syncValue(
              PublicUserSchema(
                slug: Omittable(slug),
                name: Omittable('User $slug'),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                dateCreated: DateTime(2024),
                circleCount: const Omittable(0),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: layout.sheet
                ? const Align(
                    alignment: Alignment.bottomCenter,
                    child: BannedParticipantsPanel(sheet: true),
                  )
                : const Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SizedBox(
                      width: 412,
                      child: BannedParticipantsPanel(),
                    ),
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(BannedParticipantsPanel)),
      listen: false,
    );
  }

  for (final layout in _layouts) {
    group('BannedParticipantsPanel on ${layout.name}', () {
      testWidgets('removes tile after successful unban', (tester) async {
        final unbanCompleter = Completer<void>();
        when(
          () => keeper.unbanParticipant(any()),
        ).thenAnswer((_) => unbanCompleter.future);

        await pumpPanel(tester, layout: layout, banned: ['user-1', 'user-2']);

        check(tester.widgetList(find.text('User user-1'))).length.equals(1);
        check(tester.widgetList(find.text('User user-2'))).length.equals(1);
        final unbanButtons = find.text('Unban');
        check(tester.widgetList(unbanButtons)).length.equals(2);

        await tester.tap(unbanButtons.first);
        await tester.pump();

        check(
          tester.widgetList(find.byType(CircularProgressIndicator)),
        ).length.equals(1);
        verify(() => keeper.unbanParticipant('user-1')).called(1);

        unbanCompleter.complete();
        await tester.pumpAndSettle();

        check(tester.widgetList(find.text('User user-1'))).isEmpty();
        check(tester.widgetList(find.text('User user-2'))).length.equals(1);
        check(tester.widgetList(find.text('Unban'))).length.equals(1);
      });

      testWidgets('shows empty state when no banned participants', (
        tester,
      ) async {
        await pumpPanel(tester, layout: layout, banned: []);

        check(
          tester.widgetList(find.text('No participants have been banned')),
        ).length.equals(1);
        check(tester.widgetList(find.text('Unban'))).isEmpty();
      });

      testWidgets('close button closes the banned participants panel', (
        tester,
      ) async {
        final container = await pumpPanel(
          tester,
          layout: layout,
          banned: ['user-1'],
        );
        container
            .read(sessionPresentationProvider.notifier)
            .openPanel(SessionPanel.banned);

        await tester.tap(
          find.byKey(const Key('close-banned-participants-modal')),
        );
        await tester.pump();

        check(
          container.read(sessionPresentationProvider).panel,
        ).equals(SessionPanel.none);
      });

      testWidgets('shows error dialog and keeps tile on unban failure', (
        tester,
      ) async {
        final errorCompleter = Completer<void>();
        when(
          () => keeper.unbanParticipant(any()),
        ).thenAnswer((_) => errorCompleter.future);

        await pumpPanel(tester, layout: layout, banned: ['user-1']);

        await tester.tap(find.text('Unban'));
        await tester.pump();

        errorCompleter.completeError(Exception('unban failed'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        check(tester.widgetList(find.text('User user-1'))).length.equals(1);
        check(tester.widgetList(find.text('Unban'))).length.equals(1);
        check(
          tester.widgetList(
            find.text('Something went wrong!\nPlease try again later'),
          ),
        ).length.equals(1);

        await tester.tap(find.text('Ok'));
        await tester.pumpAndSettle();

        check(
          tester.widgetList(
            find.text('Something went wrong!\nPlease try again later'),
          ),
        ).isEmpty();
      });
    });
  }

  group('BannedParticipants', () {
    testWidgets('someone unbanned and then banned again shows up again', (
      tester,
    ) async {
      final banned = ValueNotifier<List<String>>(['user-1']);
      addTearDown(banned.dispose);
      await tester.pumpWidget(
        _bannedHost(
          ValueListenableBuilder<List<String>>(
            valueListenable: banned,
            builder: (context, participants, _) => BannedParticipants(
              participants: participants,
              onUnban: (_) async {},
              onClose: null,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Unban'));
      await tester.pump();
      check(find.text('User user-1').evaluate()).isEmpty();

      banned.value = [];
      await tester.pump();
      banned.value = ['user-1'];
      await tester.pump();
      await tester.pump();

      check(find.text('User user-1').evaluate()).length.equals(1);
      check(find.text('Unban').evaluate()).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('an unban that returns after the room dropped the slug does '
        'not hide a later ban', (tester) async {
      final banned = ValueNotifier<List<String>>(['user-1']);
      addTearDown(banned.dispose);
      final unban = Completer<void>();
      await tester.pumpWidget(
        _bannedHost(
          ValueListenableBuilder<List<String>>(
            valueListenable: banned,
            builder: (context, participants, _) => BannedParticipants(
              participants: participants,
              onUnban: (_) => unban.future,
              onClose: null,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Unban'));
      await tester.pump();
      banned.value = [];
      await tester.pump();
      unban.complete();
      await tester.pump();
      banned.value = ['user-1'];
      await tester.pump();
      await tester.pump();

      check(find.text('User user-1').evaluate()).length.equals(1);
      check(find.text('Unban').evaluate()).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
