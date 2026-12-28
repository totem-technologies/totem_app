import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:material_ui/material_ui.dart';
import 'package:totem_app/features/messages/screens/compose_to_participants_screen.dart';
import 'package:totem_core/features/messages/providers/recipients_provider.dart';
import 'package:totem_app/features/messages/screens/new_message_screen.dart';
import 'package:totem_app/features/messages/screens/session_participants_screen.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/compose_to_participants_provider.dart';
import 'package:totem_core/features/messages/providers/session_participants_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _FakeMessageCache extends MessageCache {
  _FakeMessageCache() : super(SecureStorage());

  @override
  Future<ConversationPageSchema?> readInbox(String account) async => null;

  @override
  Future<void> writeInbox(String account, ConversationPageSchema page) async {}

  @override
  Future<ConversationSummarySchema?> readConversation(
    String account,
    String id,
  ) async => null;

  @override
  Future<void> writeConversation(
    String account,
    ConversationSummarySchema conversation,
  ) async {}

  @override
  Future<MessagePageSchema?> readMessages(
    String account,
    String id,
    int page,
  ) async => null;

  @override
  Future<void> writeMessages(
    String account,
    String id,
    int page,
    MessagePageSchema data,
  ) async {}

  @override
  Future<void> clearAccount(String account) async {}
}

void main() {
  test(
    'compose provider seeds recipients once, toggles selection, and sends',
    () async {
      final repository = _ComposeRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = composeToParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);

      notifier.seedRecipients(['one', 'two']);
      notifier.seedRecipients(['ignored']);
      check(container.read(provider).selected).deepEquals({'one', 'two'});

      notifier.toggleRecipient('one');
      check(container.read(provider).selected).deepEquals({'two'});

      final sending = notifier.send('hello');
      check(container.read(provider).isSending).isTrue();
      check(await sending).isTrue();
      check(container.read(provider).isSending).isFalse();
      check(repository.sent).length.equals(1);
      check(repository.sent.single.$1).equals('hello');
      check(repository.sent.single.$2.keys.toList()).deepEquals(['two']);
      final firstIds = repository.sent.single.$2;
      check(await notifier.send('hello')).isTrue();
      check(repository.sent).length.equals(2);
      check(repository.sent.last.$2['two'] == firstIds['two']).isFalse();
      for (var index = 0; index < 100; index++) {
        notifier.toggleRecipient('extra-$index');
      }
      check(container.read(provider).selected.length).equals(100);
      check(notifier.toggleRecipient('extra-over-limit')).isFalse();
      check(container.read(provider).selected.length).equals(100);
      check(await notifier.send('at limit')).isTrue();
      check(repository.sent).length.equals(3);
      repository.responseOverride = const BulkMessageResponseSchema(items: []);
      check(await notifier.send('missing response items')).isFalse();
    },
  );

  test(
    'retryLastSend reuses the failed request snapshot after edits',
    () async {
      final repository = _ComposeRepository()..failNextSend = true;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = composeToParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);
      notifier.seedRecipients(['one', 'two']);

      check(await notifier.send('original text')).isFalse();
      final failedRequest = repository.sent.single;
      notifier.toggleRecipient('two');
      check(await notifier.retryLastSend()).isTrue();

      check(repository.sent).length.equals(2);
      check(repository.sent.last.$1).equals(failedRequest.$1);
      check(repository.sent.last.$2.keys.toSet()).deepEquals({'one', 'two'});
      check(repository.sent.last.$2).deepEquals(failedRequest.$2);
      for (final recipient in failedRequest.$2.keys) {
        check(
          repository.sent.last.$2[recipient],
        ).equals(failedRequest.$2[recipient]);
      }
    },
  );

  test('concurrent retries share the pending bulk request', () async {
    final repository = _ComposeRepository()..failNextSend = true;
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_TestAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final provider = composeToParticipantsProvider('session');
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    final notifier = container.read(provider.notifier);
    notifier.seedRecipients(['one']);
    check(await notifier.send('retry me')).isFalse();

    final pending = Completer<BulkMessageResponseSchema>();
    repository.pendingResponse = pending;
    final firstRetry = notifier.retryLastSend();
    final secondRetry = notifier.retryLastSend();
    check(identical(firstRetry, secondRetry)).isTrue();
    check(repository.sent).length.equals(2);

    pending.complete(
      BulkMessageResponseSchema(
        items: [
          MessageSchema(
            id: 'message-one',
            conversationId: 'conversation-one',
            senderId: 'sender',
            text: 'retry me',
            sentAt: DateTime(2025),
            clientMessageId: repository.sent.first.$2['one']!,
          ),
        ],
      ),
    );
    check(await firstRetry).isTrue();
  });

  test(
    'resending unchanged bulk content after dismissing failure reuses IDs',
    () async {
      final repository = _ComposeRepository()..failNextSend = true;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = composeToParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);
      notifier.seedRecipients(['one', 'two']);

      check(await notifier.send('unchanged text')).isFalse();
      final failedIds = repository.sent.single.$2;
      check(await notifier.send('unchanged text')).isTrue();

      check(repository.sent.last.$2).deepEquals(failedIds);
    },
  );

  test('changed bulk content gets fresh client IDs after a failure', () async {
    final repository = _ComposeRepository()..failNextSend = true;
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_TestAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final provider = composeToParticipantsProvider('session');
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    final notifier = container.read(provider.notifier);
    notifier.seedRecipients(['one', 'two']);

    check(await notifier.send('first text')).isFalse();
    final failedIds = repository.sent.single.$2;
    check(await notifier.send('edited text')).isTrue();

    check(repository.sent.last.$1).equals('edited text');
    check(
      repository.sent.last.$2.keys.toSet(),
    ).deepEquals(failedIds.keys.toSet());
    for (final recipient in failedIds.keys) {
      check(
        repository.sent.last.$2[recipient] == failedIds[recipient],
      ).isFalse();
    }
  });

  test('compose send completes safely after provider disposal', () async {
    final repository = _ComposeRepository();
    final pending = Completer<BulkMessageResponseSchema>();
    repository.pendingResponse = pending;
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_TestAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final provider = composeToParticipantsProvider('session');
    final subscription = container.listen(provider, (_, _) {});
    final notifier = container.read(provider.notifier);
    notifier.seedRecipients(['one']);
    final sending = notifier.send('hello');
    container.dispose();
    subscription.close();
    pending.complete(const BulkMessageResponseSchema(items: []));

    check(await sending).isFalse();
  });

  test(
    'participant pagination rejects stale responses after same-account reauthentication',
    () async {
      final repository = _ComposeRepository();
      final pending = Completer<PagedSessionParticipantSchema>();
      repository.pendingParticipants = pending;
      final auth = _SwitchingAuthController('account-one');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = composeToParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);
      final oldLoad = notifier.loadParticipants();

      auth.changeAccount(null);
      container.read(provider);
      auth.changeAccount('account-one');
      container.read(provider);
      repository.pendingParticipants = null;
      await container.read(provider.notifier).loadParticipants();
      pending.complete(
        const PagedSessionParticipantSchema(
          items: [
            SessionParticipantSchema(
              name: 'Stale participant',
              slug: 'stale',
              profileAvatarSeed: null,
              profileImage: null,
            ),
          ],
          count: 2,
        ),
      );
      await oldLoad;

      final participants = container
          .read(sessionParticipantsProvider('session'))
          .items;
      check(participants).length.equals(2);
      check(participants.first.name).equals('Server participant');
    },
  );

  test(
    'participant paging shares a request and reloads after it completes',
    () async {
      final repository = _ComposeRepository();
      final pending = Completer<PagedSessionParticipantSchema>();
      repository.pendingParticipants = pending;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = sessionParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);

      final first = notifier.loadNextPage();
      final second = notifier.loadNextPage();
      final reload = notifier.reload();
      repository.pendingParticipants = null;
      pending.complete(
        const PagedSessionParticipantSchema(items: [], count: 0),
      );
      await Future.wait([first, second, reload]);

      check(repository.participantOffsets).deepEquals([0, 0]);
      check(container.read(provider).hasLoaded).isTrue();
    },
  );

  test(
    'compose send is abandoned when the signed-in account changes',
    () async {
      final repository = _ComposeRepository();
      final pending = Completer<BulkMessageResponseSchema>();
      repository.pendingResponse = pending;
      final auth = _SwitchingAuthController('account-one');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = composeToParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);
      notifier.seedRecipients(['one']);
      final sending = notifier.send('hello');

      auth.changeAccount('account-two');
      container.read(provider);
      pending.complete(const BulkMessageResponseSchema(items: []));

      check(await sending).isFalse();
      check(container.read(provider).isSending).isFalse();
    },
  );

  testWidgets('compose loads server participants and sends selected subset', (
    tester,
  ) async {
    final repository = _ComposeRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_FakeMessageCache()),
        ],
        child: MaterialApp(
          home: ComposeToParticipantsScreen(session: _session()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    check(tester.widgetList(find.text('Server participant'))).length.equals(1);
    check(tester.widgetList(find.text('Other participant'))).length.equals(1);
    await tester.tap(find.text('Other participant'));
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    repository.failNextSend = true;
    await tester.tap(find.text('Send to 1 participant'));
    await tester.pumpAndSettle();

    check(repository.sent).length.equals(1);
    check(
      tester.widgetList(find.text('Something Went Wrong')),
    ).length.equals(1);
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    check(repository.sent).length.equals(2);
    check(repository.sent.last.$1).equals('Hello');
    check(repository.sent.last.$2.keys.toList()).deepEquals(['server-0']);
    check(repository.sent.first.$2).deepEquals(repository.sent.last.$2);

    check(
      tester.widgetList(
        find.text(
          'Your message was sent to 1 participant in Space as individual conversations.',
        ),
      ),
    ).length.equals(1);
  });

  testWidgets('bulk compose explains a network send failure', (tester) async {
    final repository = _ComposeRepository()
      ..failNextSend = true
      ..sendError = AppNetworkException.noConnection();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: ComposeToParticipantsScreen(session: _session()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.text('Send to 2 participants'));
    await tester.pumpAndSettle();

    check(
      tester.widgetList(
        find.text(
          'We couldn\'t reach the server. Check your connection and try again.',
        ),
      ),
    ).length.equals(1);
  });

  testWidgets(
    'bulk compose enforces its message limit and rejects blank text',
    (tester) async {
      final repository = _ComposeRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            home: ComposeToParticipantsScreen(session: _session()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      await tester.enterText(field, '   ');
      check(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      ).isNull();

      await tester.enterText(field, List.filled(4001, 'x').join());
      await tester.pump();
      check(
        tester.widget<TextField>(field).controller!.text.length,
      ).equals(4000);
      check(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      ).isNotNull();

      await tester.enterText(field, List.filled(1334, '👩‍💻').join());
      await tester.pump();
      check(
        tester.widget<TextField>(field).controller!.text.runes.length,
      ).equals(4000);
    },
  );

  testWidgets(
    'select all explains the 100-recipient limit and preserves selection',
    (tester) async {
      final repository = _ComposeRepository()..participantTotal = 101;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            home: ComposeToParticipantsScreen(session: _session()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ComposeToParticipantsScreen)),
      );
      final provider = composeToParticipantsProvider(_session().slug);
      final initialSelection = container.read(provider).selected;

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();

      check(
        tester.widgetList(
          find.text(
            'All participants cannot be selected: the server limit is 100. Select up to 100 participants to send.',
          ),
        ),
      ).length.equals(1);
      check(container.read(provider).selected).deepEquals(initialSelection);
      check(
        container.read(sessionParticipantsProvider(_session().slug)).items,
      ).length.equals(50);
      check(repository.participantOffsets).deepEquals([0]);
    },
  );

  testWidgets(
    'select all does not change selection after incomplete pagination',
    (tester) async {
      final repository = _ComposeRepository()
        ..participantTotal = 75
        ..incompleteAfterOffset = 50;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            home: ComposeToParticipantsScreen(session: _session()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ComposeToParticipantsScreen)),
      );
      final provider = composeToParticipantsProvider(_session().slug);
      final initialSelection = container.read(provider).selected;

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();

      check(
        tester.widgetList(
          find.text(
            'Could not load every participant. Your selection was not changed.',
          ),
        ),
      ).length.equals(1);
      check(container.read(provider).selected).deepEquals(initialSelection);
      check(
        container.read(sessionParticipantsProvider(_session().slug)).items,
      ).length.equals(50);
    },
  );

  testWidgets('session participants displays server-provided participants', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(
            _SessionParticipantsRepository(),
          ),
        ],
        child: MaterialApp(
          home: SessionParticipantsScreen(session: _session()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    check(tester.widgetList(find.text('Server participant'))).length.equals(1);
    check(tester.widgetList(find.text('Vanessa'))).length.equals(0);
    check(tester.widgetList(find.text('PARTICIPANTS · 1'))).length.equals(1);
  });

  testWidgets('new message loads the next server page', (tester) async {
    final repository = _PagedMessagesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: NewMessageScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    check(repository.offsets).deepEquals([0, 1]);
    check(
      tester.widgetList(find.text('Second page recipient')),
    ).length.equals(1);
  });

  testWidgets(
    'new message retries an initial recipient failure with search retained',
    (tester) async {
      final repository = _PagedMessagesRepository()..failingOffset = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(home: NewMessageScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Sam  ');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.text('Could not load recipients.')),
      ).length.equals(1);
      check(tester.widgetList(find.text('Retry'))).length.equals(1);
      check(repository.searches).deepEquals([null, 'Sam']);

      repository.failingOffset = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.text('First page recipient')),
      ).length.equals(1);
      check(repository.searches).deepEquals([null, 'Sam', 'Sam']);
    },
  );

  testWidgets('new message keeps recipients visible after a page failure', (
    tester,
  ) async {
    final repository = _PagedMessagesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: NewMessageScreen()),
      ),
    );
    await tester.pumpAndSettle();

    repository.failingOffset = 1;
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    check(
      tester.widgetList(find.text('First page recipient')),
    ).length.equals(1);
    check(tester.widgetList(find.text('Retry'))).length.equals(1);

    repository.failingOffset = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    check(
      tester.widgetList(find.text('Second page recipient')),
    ).length.equals(1);
  });

  test('recipient paging coalesces concurrent requests', () async {
    final pending = Completer<PagedRecipientSchema>();
    final repository = _PagedMessagesRepository()..pendingPage = pending;
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_TestAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final provider = recipientsProvider(null);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);

    final requests = [
      container.read(provider.notifier).loadNextPage(),
      container.read(provider.notifier).loadNextPage(),
    ];
    pending.complete(
      PagedRecipientSchema(
        items: [_recipient('Recipient', 'recipient')],
        count: 1,
      ),
    );
    await Future.wait(requests);
    check(repository.offsets).deepEquals([0]);
  });

  test(
    'recipient discovery uses the account-wide recipient endpoint',
    () async {
      final repository = _PagedMessagesRepository()
        ..firstPageName = 'Outside-session recipient'
        ..firstPageRecentSessionSlug = 'another-session';
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = recipientsProvider(null);
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);

      await container.read(provider.notifier).loadNextPage();

      final recipients = container.read(provider).items;
      check(
        recipients.map((item) => item.name),
      ).deepEquals(['Outside-session recipient']);
      check(recipients.single.recentSessionSlug).equals('another-session');
      check(repository.offsets).deepEquals([0]);
    },
  );

  test('recipient paging keeps loaded items when a later page fails', () async {
    final repository = _PagedMessagesRepository();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_TestAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final provider = recipientsProvider(null);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);

    await container.read(provider.notifier).loadNextPage();
    repository.failingOffset = 1;
    await container.read(provider.notifier).loadNextPage();

    check(
      container.read(provider).items.map((item) => item.name),
    ).deepEquals(['First page recipient']);
    check(container.read(provider).error).isNotNull();
  });

  test(
    'recipient pagination rejects stale responses after same-account reauthentication',
    () async {
      final repository = _PagedMessagesRepository();
      final pending = Completer<PagedRecipientSchema>();
      repository.pendingPage = pending;
      final auth = _SwitchingAuthController('account-one');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final provider = recipientsProvider(null);
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final oldLoad = container.read(provider.notifier).loadNextPage();

      auth.changeAccount(null);
      container.read(provider.notifier);
      auth.changeAccount('account-one');
      container.read(provider.notifier);
      repository.pendingPage = null;
      repository.firstPageName = 'Current account recipient';
      await container.read(provider.notifier).loadNextPage();
      pending.complete(
        PagedRecipientSchema(
          items: [_recipient('Stale recipient', 'stale')],
          count: 1,
        ),
      );
      await oldLoad;

      check(
        container.read(provider).items.map((recipient) => recipient.name),
      ).deepEquals(['Current account recipient']);
    },
  );

  testWidgets('new message displays the live empty-recipient state', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(
            _EmptyMessagesRepository(),
          ),
        ],
        child: const MaterialApp(home: NewMessageScreen()),
      ),
    );
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('No recipients found.')),
    ).length.equals(1);
    check(tester.widgetList(find.text('Vanessa'))).length.equals(0);
  });
}

SessionDetailSchema _session() => SessionDetailSchema(
  slug: 'session-slug',
  title: 'Test session',
  space: MobileSpaceDetailSchema(
    slug: 'space',
    title: 'Space',
    imageLink: null,
    shortDescription: '',
    content: '',
    category: null,
    recurring: null,
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
      name: Omittable('Keeper'),
      slug: Omittable('keeper'),
      profileAvatarSeed: 'seed',
    ),
    subscribers: 0,
    price: 0,
    nextEvents: const [],
  ),
  content: '',
  seatsLeft: 1,
  duration: 60,
  start: DateTime(2025),
  attending: false,
  open: true,
  started: false,
  cancelled: false,
  joinable: false,
  ended: false,
  rsvpUrl: '',
  joinUrl: null,
  subscribeUrl: '',
  calLink: '',
  subscribed: null,
  userTimezone: null,
  meetingProvider: MeetingProviderEnum.livekit,
);

class _TestAuthController extends AuthController {
  @override
  AuthState build() => AuthState.authenticated(user: _user('test-account'));

  @override
  bool get isAuthenticated => true;

  @override
  UserSchema? get user => state.user;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}

class _SwitchingAuthController extends AuthController {
  _SwitchingAuthController(String slug) : _slug = slug;

  String? _slug;

  @override
  AuthState build() => _slug == null
      ? AuthState.unauthenticated()
      : AuthState.authenticated(user: _user(_slug!));

  void changeAccount(String? slug) {
    _slug = slug;
    state = slug == null
        ? AuthState.unauthenticated()
        : AuthState.authenticated(user: _user(slug));
  }

  @override
  bool get isAuthenticated => true;

  @override
  UserSchema? get user => state.user;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}

RecipientSchema _recipient(String name, String slug) => RecipientSchema(
  name: name,
  slug: slug,
  profileAvatarSeed: null,
  profileImage: null,
  recentSessionTitle: null,
  recentSessionStart: null,
  recentSessionSlug: null,
  allowedActions: const [],
);

UserSchema _user(String slug) => UserSchema(
  email: '$slug@example.com',
  dateCreated: DateTime(2024),
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  isMessagingKeeper: false,
  slug: Omittable(slug),
);

class _ComposeRepository implements MessagesRepository {
  final sent = <(String, Map<String, String>)>[];
  final participantOffsets = <int>[];
  var participantTotal = 2;
  int? incompleteAfterOffset;
  var failNextSend = false;
  Object? sendError;
  Completer<BulkMessageResponseSchema>? pendingResponse;
  Completer<PagedSessionParticipantSchema>? pendingParticipants;
  BulkMessageResponseSchema? responseOverride;

  @override
  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    participantOffsets.add(offset);
    final pending = pendingParticipants;
    if (pending != null) return pending.future;
    final names = ['Server participant', 'Other participant'];
    final pageCount =
        incompleteAfterOffset != null && offset >= incompleteAfterOffset!
        ? 0
        : (participantTotal - offset).clamp(0, limit).toInt();
    final items = List.generate(pageCount, (index) {
      final id = offset + index;
      return SessionParticipantSchema(
        name: id < names.length ? names[id] : 'Participant $id',
        slug: 'server-$id',
        profileAvatarSeed: null,
        profileImage: null,
      );
    });
    return PagedSessionParticipantSchema(items: items, count: participantTotal);
  }

  @override
  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  ) async {
    sent.add((text, clientMessageIds));
    final pending = pendingResponse;
    if (pending != null) return pending.future;
    if (failNextSend) {
      failNextSend = false;
      throw sendError ?? StateError('Send failed');
    }
    return responseOverride ??
        BulkMessageResponseSchema(
          items: [
            for (final entry in clientMessageIds.entries)
              MessageSchema(
                id: 'message-${entry.key}',
                conversationId: 'conversation-${entry.key}',
                senderId: 'sender',
                text: text,
                sentAt: DateTime(2025),
                clientMessageId: entry.value,
              ),
          ],
        );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SessionParticipantsRepository implements MessagesRepository {
  @override
  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  }) async => const PagedSessionParticipantSchema(
    items: [
      SessionParticipantSchema(
        name: 'Server participant',
        slug: null,
        profileAvatarSeed: 'server-seed',
        profileImage: null,
      ),
    ],
    count: 1,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PagedMessagesRepository implements MessagesRepository {
  final offsets = <int>[];
  final searches = <String?>[];
  Completer<PagedRecipientSchema>? pendingPage;
  String firstPageName = 'First page recipient';
  String? firstPageRecentSessionSlug;
  int? failingOffset;

  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    offsets.add(offset);
    searches.add(search);
    if (failingOffset == offset) throw StateError('Page failed');
    final pending = pendingPage;
    if (pending != null) return pending.future;
    return PagedRecipientSchema(
      items: [
        RecipientSchema(
          name: offset == 0 ? firstPageName : 'Second page recipient',
          slug: 'recipient-$offset',
          profileAvatarSeed: 'seed-$offset',
          profileImage: null,
          recentSessionTitle: null,
          recentSessionStart: null,
          recentSessionSlug: offset == 0 ? firstPageRecentSessionSlug : null,
          allowedActions: const [],
        ),
      ],
      count: offset == 0 ? 51 : 51,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyMessagesRepository implements MessagesRepository {
  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) async => const PagedRecipientSchema(items: [], count: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
