import 'dart:async';

import 'package:checks/checks.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

import '../../../auth/controllers/auth_controller_mock.dart';

UserSchema _user() => UserSchema(
  isMessagingKeeper: false,
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  email: 'test@example.com',
  dateCreated: DateTime(2024),
  name: const Omittable('Test User'),
  slug: const Omittable('account-a'),
  isStaff: false,
);

class _SessionScopeSignal extends ConsumerStatefulWidget {
  const _SessionScopeSignal();

  @override
  ConsumerState<_SessionScopeSignal> createState() =>
      _SessionScopeSignalState();
}

class _SessionScopeSignalState extends ConsumerState<_SessionScopeSignal> {
  @override
  void initState() {
    super.initState();
    ref.read(messageSyncProvider.notifier).setSessionActive(true);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _MessagesRepository implements MessagesRepository {
  _MessagesRepository({this.holdFirst = false});

  final bool holdFirst;
  int inboxRequests = 0;
  final firstResponse = Completer<ConversationPageSchema>();
  final secondRequest = Completer<void>();

  @override
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50}) {
    inboxRequests++;
    if (holdFirst && inboxRequests == 1) return firstResponse.future;
    if (inboxRequests == 2) secondRequest.complete();
    return Future.syncValue(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('starts foreground sync and reschedules one-shot refreshes', () {
    fakeAsync((async) {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      check(
        container.read(authControllerProvider).status,
      ).equals(AuthStatus.authenticated);
      container
          .read(messageSyncProvider.notifier)
          .didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(1);

      async
        ..elapse(const Duration(seconds: 60))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(2);

      subscription.close();
      container.dispose();
      async
        ..elapse(const Duration(minutes: 2))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(2);
    });
  });

  testWidgets('stops the root timer while a nested session is active', (
    tester,
  ) async {
    final repository = _MessagesRepository();
    final root = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(root.dispose);
    final rootSubscription = root.listen(messageSyncProvider, (_, _) {});
    addTearDown(rootSubscription.close);
    root
        .read(messageSyncProvider.notifier)
        .didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    check(repository.inboxRequests).equals(1);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: root,
        child: ProviderScope(
          overrides: [sessionScopeProvider.overrideWithValue(null)],
          // Simulate the session controller forwarding its lifecycle from
          // the nested session scope without starting a session controller.
          child: const _SessionScopeSignal(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    check(repository.inboxRequests).equals(1);
  });

  test(
    'coalesces explicit refresh triggers while a refresh is outstanding',
    () async {
      final repository = _MessagesRepository(holdFirst: true);
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);

      final notifier = container.read(messageSyncProvider.notifier);
      notifier
        ..didChangeAppLifecycleState(AppLifecycleState.resumed)
        ..refresh()
        ..refresh();
      check(repository.inboxRequests).equals(1);

      repository.firstResponse.complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
      );
      await repository.secondRequest.future;
      check(repository.inboxRequests).equals(2);
    },
  );
}
