import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/admission/declined_participants_modal.dart';
import 'package:totem_core/features/sessions/admission/declined_session_participants.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

import '../../../setup.dart';
import '../controllers/core/session_controller_mock.dart';
import '../session_test_mocks.dart';

class _FakePreferences implements SessionAdmissionPreferences {
  final values = <String, String>{};
  bool writesSucceed = true;

  @override
  String? getString(String key) => values[key];

  @override
  Future<bool> setString(String key, String value) async {
    if (!writesSucceed) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    if (!writesSucceed) return false;
    values.remove(key);
    return true;
  }
}

Override _profiles() => userProfileProvider.overrideWith(
  (ref, slug) => Future.syncValue(
    PublicUserSchema(
      slug: Omittable(slug),
      name: Omittable('User $slug'),
      profileAvatarType: ProfileAvatarTypeEnum.td,
      circleCount: const Omittable(0),
      dateCreated: DateTime(2024),
    ),
  ),
);

void main() {
  setUpAll(setupAppConfig);

  group('DeclinedParticipantsPanel', () {
    Future<ProviderContainer> pumpPanel(
      WidgetTester tester, {
      required SessionRoomState? state,
      List<Override> overrides = const [],
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides,
            currentSessionProvider.overrideWith(
              (ref) => MockSessionController(),
            ),
            currentSessionStateProvider.overrideWith((ref) => state),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DeclinedParticipantsPanel()),
          ),
        ),
      );
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DeclinedParticipantsPanel)),
        listen: false,
      );
      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.declined);
      await tester.pump();
      return container;
    }

    Future<void> closeAndCheck(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await tester.tap(
        find.byKey(const Key('close-declined-participants-modal')),
      );
      await tester.pump();
      check(
        container.read(sessionPresentationProvider).panel,
      ).equals(SessionPanel.none);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    testWidgets('lists declined participants and closes', (tester) async {
      final preferences = _FakePreferences();
      final state = MockSessionRoomState();
      when(() => state.roomState).thenReturn(
        const RoomState(
          sessionSlug: 'test-session',
          version: 1,
          status: RoomStatus.waitingRoom,
          turnState: TurnState.idle,
          statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
          talkingOrder: [],
          keeper: 'keeper-1',
          roundNumber: 1,
        ),
      );
      final container = await pumpPanel(
        tester,
        state: state,
        overrides: [
          sessionAdmissionPreferencesProvider.overrideWith(
            (ref) async => preferences,
          ),
          _profiles(),
        ],
      );
      final declined = declinedSessionParticipantsProvider(
        'test-session',
        'keeper-1',
      );
      await container.read(declined.future);
      await container.read(declined.notifier).decline('user-1');
      await tester.pump();
      await tester.pump();

      check(find.text('User user-1').evaluate()).length.equals(1);
      check(find.text('Allow').evaluate()).length.equals(1);
      await closeAndCheck(tester, container);
    });

    testWidgets('without session state shows the empty panel and closes', (
      tester,
    ) async {
      final container = await pumpPanel(tester, state: null);

      check(find.text('Declined Participants').evaluate()).length.equals(1);
      check(
        find.text('No participants have been declined').evaluate(),
      ).length.equals(1);
      await closeAndCheck(tester, container);
    });
  });

  testWidgets('allows a declined participant without joining them', (
    tester,
  ) async {
    final preferences = _FakePreferences();
    final container = ProviderContainer(
      overrides: [
        sessionAdmissionPreferencesProvider.overrideWith(
          (ref) async => preferences,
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
    );
    addTearDown(container.dispose);

    final provider = declinedSessionParticipantsProvider(
      'test-session',
      'keeper-1',
    );
    await container.read(provider.future);
    await container.read(provider.notifier).decline('user-1');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: DeclinedParticipants(
              sessionSlug: 'test-session',
              keeperIdentity: 'keeper-1',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    check(tester.widgetList(find.text('User user-1'))).length.equals(1);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    check(container.read(provider).requireValue).isEmpty();
    check(tester.widgetList(find.text('User user-1'))).isEmpty();
    check(
      tester.widgetList(find.text('No participants have been declined')),
    ).length.equals(1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('keeps a participant visible and allows retry after failure', (
    tester,
  ) async {
    final preferences = _FakePreferences();
    final container = ProviderContainer(
      overrides: [
        sessionAdmissionPreferencesProvider.overrideWith(
          (ref) async => preferences,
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
    );
    addTearDown(container.dispose);

    final provider = declinedSessionParticipantsProvider(
      'test-session',
      'keeper-1',
    );
    await container.read(provider.future);
    await container.read(provider.notifier).decline('user-1');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: DeclinedParticipants(
              sessionSlug: 'test-session',
              keeperIdentity: 'keeper-1',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    preferences.writesSucceed = false;
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    check(tester.widgetList(find.text('User user-1'))).length.equals(1);
    final pendingAllowButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Allow'),
    );
    check(pendingAllowButton.onPressed).isNull();

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final retryAllowButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Allow'),
    );
    check(retryAllowButton.onPressed).isNotNull();
    preferences.writesSucceed = true;
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    check(container.read(provider).requireValue).isEmpty();
    check(tester.widgetList(find.text('User user-1'))).isEmpty();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
