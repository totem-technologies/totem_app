import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';

import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';

import '../../../../auth/controllers/auth_controller_mock.dart';
import '../../../../setup.dart';
import '../../controllers/core/session_controller_mock.dart';
import '../../session_test_fixtures.dart';

class _FakeMessagesRepository implements MessagesRepository {
  _FakeMessagesRepository();

  static const unreadCount = 3;
  int calls = 0;

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async {
    calls++;
    return const ConversationPageSchema(
      count: 0,
      items: [],
      totalUnreadCount: unreadCount,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder findPendingBadge() {
  return find.byWidgetPredicate((widget) {
    if (widget is! Container) return false;
    final decoration = widget.decoration;
    if (decoration is! BoxDecoration) return false;
    return decoration.color == AppTheme.green &&
        decoration.shape == BoxShape.circle;
  });
}

void main() {
  setUpAll(setupAppConfig);

  setUp(() {
    LeakTesting.settings = LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    );
  });

  Future<void> pumpWidget(
    WidgetTester tester, {
    required Widget child,
    List<Object?> overrides = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides.cast(),
          userProfileProvider.overrideWith(
            (ref, slug) => Future.syncValue(
              PublicUserSchema(
                slug: Omittable(slug),
                name: Omittable(slug),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                dateCreated: DateTime(2024),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              // Production pins the bar to the bottom; without this the
              // scaffold stretches the bar and LayoutBuilder sees full width.
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'shows Direct unread and opens Direct independently of Everyone',
    (tester) async {
      final repository = _FakeMessagesRepository();
      await pumpWidget(
        tester,
        child: const ActionBarChatButton(),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ActionBarChatButton)),
        listen: false,
      );
      await tester.pumpAndSettle();
      await container.read(inboxUnreadProvider('account-a').notifier).refresh();
      await tester.pump();
      final callsBeforeIdle = repository.calls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));

      check(repository.calls).equals(callsBeforeIdle);

      check(tester.widgetList(findPendingBadge())).length.equals(1);
      check(
        container.read(sessionPresentationProvider).everyoneUnread,
      ).isFalse();
      check(container.read(sessionChatSelectedProvider)).isFalse();
      await tester.tap(find.byType(ActionBarChatButton));
      await tester.pump();
      check(
        container.read(sessionPresentationProvider).directChatRequest,
      ).equals(1);
      check(container.read(sessionChatSelectedProvider)).isTrue();

      await tester.tap(find.byType(ActionBarChatButton));
      await tester.pump();
      check(container.read(sessionChatSelectedProvider)).isFalse();
      check(tester.widgetList(findPendingBadge())).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows incoming Everyone unread and clears it when opened', (
    tester,
  ) async {
    final session = FakeSessionController();
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
        ),
        currentSessionProvider.overrideWith((ref) => session),
      ],
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    session.addSessionChatMessage(
      const SessionChatMessage(
        message: 'Everyone message',
        timestamp: 1,
        id: 'everyone-1',
        sender: false,
        senderIdentity: 'keeper-1',
      ),
    );
    await tester.pump();

    check(tester.widgetList(findPendingBadge())).length.equals(1);
    await tester.tap(find.byType(ActionBarChatButton));
    await tester.pump();

    check(container.read(sessionPresentationProvider).everyoneUnread).isFalse();
    check(tester.widgetList(findPendingBadge())).isEmpty();

    container.read(sessionPresentationProvider.notifier).openDirectChat();
    session.addSessionChatMessage(
      const SessionChatMessage(
        message: 'Another Everyone message',
        timestamp: 2,
        id: 'everyone-2',
        sender: false,
        senderIdentity: 'keeper-1',
      ),
    );
    await tester.pump();
    check(container.read(sessionPresentationProvider).everyoneUnread).isTrue();
    check(tester.widgetList(findPendingBadge())).length.equals(1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
